// SPDX-License-Identifier: Apache-2.0
// New object per observation. No dependency on the driver or sequence item.
class i3c_transfer extends uvm_sequence_item;
  time started,finished;
  realtime sdr_ack_ns,sdr_first_t_ns;
  bit aborted_by_reset,malformed;
  bit dead_bus_candidate;
  realtime dead_bus_wait_ns;
  i3c_topology_pkg::sdr_error_t sdr_error=i3c_topology_pkg::SDR_ERROR_NONE;
  i3c_topology_pkg::sdr_recovery_t sdr_recovery=i3c_topology_pkg::SDR_RECOVERY_NONE;
  longint unsigned start_cycle;
  logic [31:0] words[$];
  bit hdr,hdr_bt;
  i3c_topology_pkg::ddr_phase_t hdr_ddr_phase=i3c_topology_pkg::DDR_PRIVATE;
  bt_status_t hdr_bt_status;
  logic [7:0] hdr_bt_format;
  logic [31:0] hdr_bt_command;
  bit hdr_bt_crc32,hdr_bt_target_clock;
  int unsigned hdr_bt_delay_bytes;
  logic [15:0] command;
  logic [1:0] preambles[$];
  logic [1:0] parity[$];
  logic [4:0] crc;
  logic [3:0] token;
  bit has_crc;
  bit rejected;
  bit terminated;
  logic [9:0] address;
  logic read_en;
  logic [7:0] header;
  logic header_ack;
  logic ninth[$];
  bit restarted;
  bit repeated_end;
  bit ten_bit;
  int unsigned segment;
  string reason;
  bit identity_confirmed,address_conflict;
  bit group_addressed,target_reset_pattern;
  bit [127:0] observed_group_members,reset_targets;
  logic [6:0] assigned_group;
  logic [63:0] target_identity;
  logic [7:0] observed_ccc,observed_defining;
  function bit get_hdr_ddr_ccc_payload(output logic [7:0] payload[$],input int expected_bytes=-1);
    int first,wire_bytes;
    payload.delete();
    if(!hdr || hdr_bt || hdr_ddr_phase==i3c_topology_pkg::DDR_PRIVATE ||
       aborted_by_reset || malformed || rejected || terminated || !has_crc) return 0;
    first=hdr_ddr_phase==i3c_topology_pkg::DDR_CCC_SELECTOR?0:1;
    if(words.size()<first) return 0;
    wire_bytes=2*(words.size()-first);
    if(expected_bytes>=0) begin
      if(hdr_ddr_phase==i3c_topology_pkg::DDR_CCC_SELECTOR && !read_en && expected_bytes==0) begin
        if(wire_bytes!=2 || words[0][15:0]!==16'h0000) return 0;
      end else begin
        if(wire_bytes!=expected_bytes+expected_bytes%2) return 0;
        if(expected_bytes%2 && words[$][7:0]!==8'h00) return 0;
      end
    end
    for(int i=first;i<words.size();i++) begin
      if(expected_bytes<0 || payload.size()<expected_bytes) payload.push_back(words[i][15:8]);
      if(expected_bytes<0 || payload.size()<expected_bytes) payload.push_back(words[i][7:0]);
    end
    return 1;
  endfunction
  function bit is_setaasa();
    return !hdr && !hdr_bt && !aborted_by_reset && !malformed &&
           header===8'hfc && header_ack===1 && words.size()==1 && ninth.size()==1 &&
           words[0][7:0]===i3c_topology_pkg::SETAASA &&
           ninth[0]===~^i3c_topology_pkg::SETAASA;
  endfunction

  function bit get_bus_context(output logic [7:0] bus_context,
                               output logic [7:0] context_data[$],
                               input int unsigned hdr_context_data_count=0);
    bus_context='x;
    context_data.delete();
    if(hdr && !hdr_bt && observed_ccc===i3c_topology_pkg::SETBUSCON &&
       header===8'hfc && header_ack===1) begin
      logic [7:0] payload[$];
      if(!get_hdr_ddr_ccc_payload(payload,hdr_context_data_count+1)) return 0;
      bus_context=payload[0];
      for(int i=1;i<payload.size();i++) context_data.push_back(payload[i]);
      return 1;
    end
    if(aborted_by_reset || malformed || header!==8'hfc || header_ack!==1 ||
       observed_ccc!==i3c_topology_pkg::SETBUSCON || words.size()<2) return 0;
    if(hdr_bt) begin
      if(hdr_bt_status!=BT_OK || terminated ||
         !bt_has_context_length(words.size(),hdr_context_data_count,words[words.size()-1][7:0])) return 0;
      foreach(words[i]) if($isunknown(words[i][7:0])) return 0;
      bus_context=words[0][7:0];
      for(int i=1;i<=hdr_context_data_count;i++) context_data.push_back(words[i][7:0]);
      return 1;
    end
    if(hdr || ninth.size()!=words.size()) return 0;
    foreach(words[i])
      if($isunknown(words[i][7:0]) || ninth[i]!==~^words[i][7:0]) return 0;
    bus_context=words[1][7:0];
    for(int i=2;i<words.size();i++) context_data.push_back(words[i][7:0]);
    return 1;
  endfunction

  function bit get_length_word(output logic [15:0] length,
      output logic [7:0] ibi_length,output bit has_ibi);
    length='x; ibi_length='x; has_ibi=0;
    if(hdr || aborted_by_reset || malformed || !read_en || header_ack!==1 ||
       !(observed_ccc inside {8'h8b,8'h8c}) || $isunknown(observed_ccc) ||
       !(words.size() inside {2,3}) || (words.size()==3 && observed_ccc!==8'h8c) ||
       ninth.size()!=words.size()) return 0;
    foreach(words[i])
      if($isunknown(words[i][7:0]) || ninth[i]!==(i+1<words.size())) return 0;
    length={words[0][7:0],words[1][7:0]};
    has_ibi=words.size()==3;
    if(has_ibi) ibi_length=words[2][7:0];
    return 1;
  endfunction

  function bit get_bridge_targets(output i3c_topology_pkg::bridge_targets_t targets);
    targets.delete();
    if(aborted_by_reset || malformed || !restarted ||
       read_en!==0 || header_ack!==1 || group_addressed ||
       observed_ccc!==i3c_topology_pkg::SETBRGTGT) return 0;
    if(hdr_bt) begin
      if(hdr_bt_status!=BT_OK || terminated) return 0;
    end else begin
      if(hdr || ninth.size()!=words.size()) return 0;
      foreach(words[i]) if(ninth[i]!==~^words[i][7:0]) return 0;
    end
    return i3c_topology_pkg::decode_bridge_targets(header[7:1],words,targets);
  endfunction

  function bit get_routes(output i3c_topology_pkg::routing_entries_t routes);
    routes.delete();
    if(aborted_by_reset || malformed || !restarted ||
       read_en!==0 || header_ack!==1 || group_addressed ||
       observed_ccc!==i3c_topology_pkg::SETROUTE) return 0;
    if(hdr_bt) begin
      if(hdr_bt_status!=BT_OK || terminated) return 0;
    end else begin
      if(hdr || ninth.size()!=words.size()) return 0;
      foreach(words[i]) if(ninth[i]!==~^words[i][7:0]) return 0;
    end
    return i3c_topology_pkg::decode_routes(header[7:1],words,routes);
  endfunction

  function bit get_virtual_caps(output i3c_topology_pkg::virtual_caps_t caps);
    logic [7:0] bytes_q[$];
    caps='0;
    if(aborted_by_reset || malformed || read_en!==1 || header_ack!==1 ||
       group_addressed || observed_ccc!==i3c_topology_pkg::GETCAPS ||
       observed_defining!==i3c_topology_pkg::VTCAPS) return 0;
    if(hdr_bt) begin
      if(hdr_bt_status!=BT_OK || terminated || words.size()!=2) return 0;
    end else begin
      if(hdr || ninth.size()!=words.size()) return 0;
      foreach(words[i]) if(ninth[i]!==(i+1<words.size())) return 0;
    end
    foreach(words[i]) bytes_q.push_back(words[i][7:0]);
    return i3c_topology_pkg::decode_virtual_caps(bytes_q,caps);
  endfunction

  function bit get_vendor_test_mode(output bit enabled);
    enabled=0;
    if(hdr || hdr_bt || aborted_by_reset || malformed || header!==8'hfc ||
       header_ack!==1 || words.size()!=2 || ninth.size()!=2 ||
       words[0]!==32'(i3c_topology_pkg::ENTTM) || !(words[1] inside {32'd0,32'd1})) return 0;
    foreach(words[i]) if($isunknown(words[i]) || ninth[i]!==~^words[i][7:0]) return 0;
    enabled=words[1][0];
    return 1;
  endfunction

  function bit get_test_pattern(output logic [31:0] pattern,output int unsigned count);
    pattern=0; count=0;
    if(aborted_by_reset || malformed || read_en!==1 || header_ack!==1 || group_addressed ||
       observed_ccc!==i3c_topology_pkg::GETCAPS ||
       observed_defining!==i3c_topology_pkg::TESTPAT) return 0;
    if(hdr_bt) begin
      if(hdr_bt_status!=BT_OK || terminated || words.size()!=4) return 0;
    end else begin
      if(hdr || !(words.size() inside {[1:4]}) || ninth.size()!=words.size()) return 0;
      foreach(ninth[i])
        if($isunknown(ninth[i]) || (i+1<words.size() && ninth[i]!==1)) return 0;
    end
    foreach(words[i]) if($isunknown(words[i][7:0])) return 0;
    foreach(words[i]) pattern[31-8*i-:8]=words[i][7:0];
    count=words.size();
    return 1;
  endfunction

  function bit get_controller_role_reply(output logic [7:0] reply,
                                          output bit committed);
    reply='x; committed=0;
    if(hdr || aborted_by_reset || malformed || observed_ccc!==8'h91 ||
       !read_en || header_ack!==1 || words.size()!=1 || ninth.size()!=1 ||
       $isunknown(header) || ninth[0]!==0 ||
       words[0][7:0]!=={header[7:1],~^header[7:1]}) return 0;
    reply=words[0][7:0];
    committed=!repeated_end;
    return 1;
  endfunction

  function bit get_handoff_preparation(output logic [15:0] value,output int unsigned count);
    value='x; count=0;
    if((hdr && !hdr_bt) || aborted_by_reset || malformed || !read_en || header_ack!==1 ||
       observed_defining!==i3c_topology_pkg::ROLE_SELECTOR) return 0;
    if(hdr_bt ? hdr_bt_status!=BT_OK || terminated : words.size()!=ninth.size()) return 0;
    case(observed_ccc)
      i3c_topology_pkg::GETSTATUS: if(words.size()!=2) return 0;
      i3c_topology_pkg::GETMXDS: if(words.size()!=1) return 0;
      i3c_topology_pkg::GETCAPS: if(!(words.size() inside {1,2})) return 0;
      default: return 0;
    endcase
    foreach(words[i])
      if($isunknown(words[i][7:0]) || (!hdr_bt && ninth[i]!==bit'(i+1<words.size()))) return 0;
    count=words.size();
    value=count==2?{words[0][7:0],words[1][7:0]}:{8'b0,words[0][7:0]};
    return 1;
  endfunction

  // Use after the caller identifies an SDR read observation as a Mode 0 IBI.
  function i3c_topology_pkg::mode0_timestamp_t get_mode0_ibi_timestamp(
      input logic [7:0] nominal_frequency='x);
    logic [7:0] payload[$];
    if(hdr || aborted_by_reset || malformed || restarted || read_en!==1 || header_ack!==1 ||
       !$isunknown(observed_ccc) || words.size()<4 || ninth.size()<4 ||
       ninth[0]!==1 || ninth[1]!==1 || ninth[2]!==1) return '{default:0};
    for(int i=0;i<4;i++) payload.push_back(words[i][7:0]);
    return i3c_topology_pkg::decode_mode0_timestamp(payload,sdr_ack_ns,sdr_first_t_ns,nominal_frequency);
  endfunction

  // Use after identifying a target-initiated SDR IBI.
  function bit get_pending_read_notice(output i3c_topology_pkg::pending_read_notice_t notice);
    notice.source='x; notice.mdb='x; notice.context_bytes.delete(); notice.context_truncated=0;
    if(hdr || hdr_bt || aborted_by_reset || malformed || restarted || read_en!==1 ||
       header_ack!==1 || !$isunknown(observed_ccc) || $isunknown(header) ||
       !i3c_topology_pkg::valid_dynamic(header[7:1]) || !words.size() ||
       ninth.size()!=words.size() ||
       !i3c_topology_pkg::is_pending_read_mdb(words[0][7:0])) return 0;
    foreach(words[i]) if($isunknown({words[i][7:0],ninth[i]}) ||
                        (i+1<words.size() && ninth[i]!==1)) return 0;
    notice.source=header[7:1];
    notice.mdb=words[0][7:0];
    for(int i=1;i<words.size();i++) notice.context_bytes.push_back(words[i][7:0]);
    notice.context_truncated=ninth[ninth.size()-1]===1;
    return 1;
  endfunction

  function bit get_pending_read_hdr_bt(input i3c_topology_pkg::pending_read_notice_t notice,
      input logic [31:0] command,input int unsigned expected_bytes,output bt_bytes_t payload);
    payload.delete();
    if(!hdr_bt || aborted_by_reset || malformed || terminated || rejected || !has_crc ||
       hdr_bt_status!=BT_OK || read_en!==1 || header_ack!==1 || !$isunknown(observed_ccc) ||
       $isunknown({notice.source,command,expected_bytes}) ||
       !i3c_topology_pkg::is_pending_read_mdb(notice.mdb) || !expected_bytes ||
       address!=={3'b0,notice.source} || hdr_bt_command!==command ||
       words.size()!=64'(expected_bytes)+(expected_bytes%2)) return 0;
    if(expected_bytes%2 && words[words.size()-1]!==0) return 0;
    for(int i=0;i<expected_bytes;i++) payload.push_back(words[i][7:0]);
    return 1;
  endfunction

  function bit get_pending_read_hdr_ddr(input i3c_topology_pkg::pending_read_notice_t notice,
      input logic [7:0] opcode,input int unsigned expected_bytes,output bt_bytes_t payload);
    payload.delete();
    if(!hdr || hdr_bt || aborted_by_reset || malformed || terminated || rejected || !has_crc ||
       read_en!==1 || $isunknown({notice.source,opcode,expected_bytes}) ||
       !i3c_topology_pkg::is_pending_read_mdb(notice.mdb) || !expected_bytes ||
       address!=={3'b0,notice.source} || command[15:8]!==opcode ||
       words.size()!=(64'(expected_bytes)+1)/2) return 0;
    if(expected_bytes%2 && words[words.size()-1][7:0]!==0) return 0;
    foreach(words[i]) begin
      payload.push_back(words[i][15:8]);
      if(payload.size()<expected_bytes) payload.push_back(words[i][7:0]);
    end
    return 1;
  endfunction

  function bit get_timing_information(output logic [31:0] timing_bytes);
    timing_bytes='x;
    if((hdr && !hdr_bt) || aborted_by_reset || malformed || read_en!==1 || header_ack!==1 ||
       observed_ccc!==i3c_topology_pkg::GETXTIME || words.size()!=4) return 0;
    if(hdr_bt ? hdr_bt_status!=BT_OK || terminated : ninth.size()!=4) return 0;
    foreach(words[i])
      if($isunknown(words[i][7:0]) || (!hdr_bt && ninth[i]!==bit'(i<3))) return 0;
    timing_bytes={words[0][7:0],words[1][7:0],words[2][7:0],words[3][7:0]};
    return 1;
  endfunction

  function bit get_exchange_timing_profile(output i3c_topology_pkg::exchange_timing_profile_t profile);
    logic [31:0] bytes_q;
    profile='0;
    if(!get_timing_information(bytes_q)) return 0;
    return i3c_topology_pkg::decode_exchange_timing(bytes_q,profile);
  endfunction

  function bit get_endxfer_readback(output logic [7:0] selector,setting);
    selector='x; setting='x;
    if(hdr || hdr_bt || aborted_by_reset || malformed || read_en!==1 ||
       header_ack!==1 || group_addressed || observed_ccc!==i3c_topology_pkg::ENDXFER_DIRECT ||
       !(observed_defining inside {i3c_topology_pkg::ENDXFER_SETUP,i3c_topology_pkg::ENDXFER_APPLY}) ||
       words.size()!=1 || ninth.size()!=1 || ninth[0]!==0 ||
       !i3c_topology_pkg::valid_ddr_endxfer(words[0][7:0])) return 0;
    selector=observed_defining; setting=words[0][7:0];
    return 1;
  endfunction

  function bit get_hdr_bt_reset_action(output logic [7:0] selector,value);
    selector='x; value='x;
    if(!hdr_bt || aborted_by_reset || malformed || !read_en || header_ack!==1 ||
       observed_ccc!==i3c_topology_pkg::RSTACT_DIRECT ||
       !bt_query_selector_supported(observed_ccc,observed_defining) ||
       hdr_bt_status!=BT_OK || terminated || words.size()!=1 ||
       $isunknown(words[0][7:0])) return 0;
    selector=observed_defining; value=words[0][7:0];
    return 1;
  endfunction

  function bit get_status_word(output logic [15:0] word);
    word='x;
    if((hdr && !hdr_bt) || aborted_by_reset || malformed || observed_ccc!==8'h90 ||
       observed_defining===i3c_topology_pkg::ROLE_SELECTOR ||
       !read_en || header_ack!==1 || words.size()!=2 ||
       $isunknown({words[0][7:0],words[1][7:0]})) return 0;
    if(hdr_bt ? hdr_bt_status!=BT_OK || terminated :
       ninth.size()!=2 || ninth[0]!==1 || ninth[1]!==0) return 0;
    word={words[0][7:0],words[1][7:0]};
    return 1;
  endfunction
  logic [6:0] assigned_address;
  `uvm_object_utils(i3c_transfer)
  virtual function void do_copy(uvm_object rhs);
    i3c_transfer source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    started=source.started;
    finished=source.finished;
    sdr_ack_ns=source.sdr_ack_ns; sdr_first_t_ns=source.sdr_first_t_ns;
    aborted_by_reset=source.aborted_by_reset;
    malformed=source.malformed;
    dead_bus_candidate=source.dead_bus_candidate;
    dead_bus_wait_ns=source.dead_bus_wait_ns;
    sdr_error=source.sdr_error;
    sdr_recovery=source.sdr_recovery;
    start_cycle=source.start_cycle;
    target_identity=source.target_identity; identity_confirmed=source.identity_confirmed;
    observed_ccc=source.observed_ccc; observed_defining=source.observed_defining;
    assigned_address=source.assigned_address;
    address_conflict=source.address_conflict;
    group_addressed=source.group_addressed;
    target_reset_pattern=source.target_reset_pattern;
    observed_group_members=source.observed_group_members;
    reset_targets=source.reset_targets;
    assigned_group=source.assigned_group;
    words=source.words;
    hdr=source.hdr; hdr_bt=source.hdr_bt;
    hdr_ddr_phase=source.hdr_ddr_phase;
    hdr_bt_status=source.hdr_bt_status; hdr_bt_format=source.hdr_bt_format;
    hdr_bt_command=source.hdr_bt_command; hdr_bt_crc32=source.hdr_bt_crc32;
    hdr_bt_target_clock=source.hdr_bt_target_clock;
    hdr_bt_delay_bytes=source.hdr_bt_delay_bytes;
    command=source.command;
    preambles=source.preambles;
    parity=source.parity;
    crc=source.crc;
    token=source.token;
    has_crc=source.has_crc;
    rejected=source.rejected;
    terminated=source.terminated;
    address=source.address;
    read_en=source.read_en;
    header=source.header;
    header_ack=source.header_ack;
    ninth=source.ninth;
    restarted=source.restarted;
    repeated_end=source.repeated_end;
    ten_bit=source.ten_bit;
    segment=source.segment;
    reason=source.reason;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_transfer other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(target_identity!==other.target_identity || identity_confirmed!=other.identity_confirmed ||
       observed_ccc!==other.observed_ccc || observed_defining!==other.observed_defining ||
       assigned_address!==other.assigned_address ||
       address_conflict!=other.address_conflict) return 0;
    if(group_addressed!=other.group_addressed || target_reset_pattern!=other.target_reset_pattern ||
       observed_group_members!=other.observed_group_members || reset_targets!=other.reset_targets ||
       assigned_group!==other.assigned_group) return 0;
    if(dead_bus_candidate!=other.dead_bus_candidate ||
       dead_bus_wait_ns!=other.dead_bus_wait_ns) return 0;
    if(sdr_error!=other.sdr_error || sdr_recovery!=other.sdr_recovery) return 0;
    if(words!==other.words) return 0;
    if(hdr!==other.hdr || hdr_bt!=other.hdr_bt) return 0;
    if(hdr_ddr_phase!=other.hdr_ddr_phase) return 0;
    if(hdr_bt && (hdr_bt_status!=other.hdr_bt_status || hdr_bt_format!==other.hdr_bt_format ||
       hdr_bt_command!==other.hdr_bt_command || hdr_bt_crc32!=other.hdr_bt_crc32 ||
       hdr_bt_target_clock!=other.hdr_bt_target_clock ||
       hdr_bt_delay_bytes!=other.hdr_bt_delay_bytes)) return 0;
    if(command!==other.command) return 0;
    if(preambles!==other.preambles) return 0;
    if(parity!==other.parity) return 0;
    if(crc!==other.crc) return 0;
    if(token!==other.token) return 0;
    if(has_crc!==other.has_crc) return 0;
    if(rejected!==other.rejected) return 0;
    if(terminated!==other.terminated) return 0;
    if(address!==other.address) return 0;
    if(read_en!==other.read_en) return 0;
    if(header!==other.header) return 0;
    if(header_ack!==other.header_ack) return 0;
    if(ninth!==other.ninth) return 0;
    if(restarted!==other.restarted) return 0;
    if(repeated_end!==other.repeated_end) return 0;
    if(ten_bit!==other.ten_bit) return 0;
    if(segment!==other.segment) return 0;
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="i3c_transfer";
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    text={text,$sformatf(" aborted_by_reset=%0h",aborted_by_reset)};
    text={text,$sformatf(" malformed=%0h",malformed)};
    text={text,$sformatf(" start_cycle=%0h",start_cycle)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    text={text,$sformatf(" hdr=%0h",hdr)};
    text={text,$sformatf(" command=%0h",command)};
    foreach(preambles[i]) text={text,$sformatf(" preambles[%0d]=%0h",i,preambles[i])};
    foreach(parity[i]) text={text,$sformatf(" parity[%0d]=%0h",i,parity[i])};
    text={text,$sformatf(" crc=%0h",crc)};
    text={text,$sformatf(" token=%0h",token)};
    text={text,$sformatf(" has_crc=%0h",has_crc)};
    text={text,$sformatf(" rejected=%0h",rejected)};
    text={text,$sformatf(" terminated=%0h",terminated)};
    text={text,$sformatf(" address=%0h",address)};
    text={text,$sformatf(" read_en=%0h",read_en)};
    text={text,$sformatf(" header=%0h",header)};
    text={text,$sformatf(" header_ack=%0h",header_ack)};
    foreach(ninth[i]) text={text,$sformatf(" ninth[%0d]=%0h",i,ninth[i])};
    text={text,$sformatf(" restarted=%0h",restarted)};
    text={text,$sformatf(" repeated_end=%0h",repeated_end)};
    text={text,$sformatf(" ten_bit=%0h",ten_bit)};
    text={text,$sformatf(" segment=%0h",segment)};
    if(hdr_bt)
      text={text,$sformatf(" hdr_bt status=%s format=%h command=%h",
                          hdr_bt_status.name(),hdr_bt_format,hdr_bt_command)};
    if(hdr && !hdr_bt)
      text={text,$sformatf(" hdr_ddr phase=%s ccc=%h defining=%h",
                          hdr_ddr_phase.name(),observed_ccc,observed_defining)};
    if(group_addressed)
      text={text,$sformatf(" group_members=%032h",observed_group_members)};
    if(!$isunknown(assigned_group))
      text={text,$sformatf(" assigned_group=%02h",assigned_group)};
    if(target_reset_pattern)
      text={text,$sformatf(" reset_invalidated=%032h",reset_targets)};
    if(dead_bus_candidate)
      text={text,$sformatf(" dead_bus_wait_ns=%0.3f",dead_bus_wait_ns)};
    if(sdr_error!=i3c_topology_pkg::SDR_ERROR_NONE)
      text={text,$sformatf(" sdr_error=%s sdr_recovery=%s",sdr_error.name(),sdr_recovery.name())};
    text={text," ",reason};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
    recorder.record_field("aborted_by_reset",aborted_by_reset,$bits(aborted_by_reset),UVM_HEX);
    recorder.record_field("malformed",malformed,$bits(malformed),UVM_HEX);
    recorder.record_field("start_cycle",start_cycle,$bits(start_cycle),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    recorder.record_field("hdr",hdr,$bits(hdr),UVM_HEX);
    if(hdr && !hdr_bt) begin
      recorder.record_string("hdr_ddr_phase",hdr_ddr_phase.name());
      recorder.record_field("observed_ccc",observed_ccc,8,UVM_HEX);
      recorder.record_field("observed_defining",observed_defining,8,UVM_HEX);
    end
    recorder.record_field("command",command,$bits(command),UVM_HEX);
    foreach(preambles[i]) recorder.record_field($sformatf("preambles[%0d]",i),preambles[i],$bits(preambles[i]),UVM_HEX);
    foreach(parity[i]) recorder.record_field($sformatf("parity[%0d]",i),parity[i],$bits(parity[i]),UVM_HEX);
    recorder.record_field("crc",crc,$bits(crc),UVM_HEX);
    recorder.record_field("token",token,$bits(token),UVM_HEX);
    recorder.record_field("has_crc",has_crc,$bits(has_crc),UVM_HEX);
    recorder.record_field("rejected",rejected,$bits(rejected),UVM_HEX);
    recorder.record_field("terminated",terminated,$bits(terminated),UVM_HEX);
    recorder.record_field("address",address,$bits(address),UVM_HEX);
    recorder.record_field("read_en",read_en,$bits(read_en),UVM_HEX);
    recorder.record_field("header",header,$bits(header),UVM_HEX);
    recorder.record_field("header_ack",header_ack,$bits(header_ack),UVM_HEX);
    foreach(ninth[i]) recorder.record_field($sformatf("ninth[%0d]",i),ninth[i],$bits(ninth[i]),UVM_HEX);
    recorder.record_field("restarted",restarted,$bits(restarted),UVM_HEX);
    recorder.record_field("repeated_end",repeated_end,$bits(repeated_end),UVM_HEX);
    recorder.record_field("ten_bit",ten_bit,$bits(ten_bit),UVM_HEX);
    recorder.record_field("segment",segment,$bits(segment),UVM_HEX);
    recorder.record_field("group_addressed",group_addressed,$bits(group_addressed),UVM_BIN);
    recorder.record_field("observed_group_members",observed_group_members,$bits(observed_group_members),UVM_HEX);
    recorder.record_field("assigned_group",assigned_group,$bits(assigned_group),UVM_HEX);
    recorder.record_field("target_reset_pattern",target_reset_pattern,$bits(target_reset_pattern),UVM_BIN);
    if(dead_bus_candidate) begin
      recorder.record_field("dead_bus_candidate",1,1,UVM_BIN);
      recorder.record_string("dead_bus_wait_ns",$sformatf("%0.3f",dead_bus_wait_ns));
    end
    if(sdr_error!=i3c_topology_pkg::SDR_ERROR_NONE) begin
      recorder.record_string("sdr_error",sdr_error.name());
      recorder.record_string("sdr_recovery",sdr_recovery.name());
    end
    recorder.record_field("reset_targets",reset_targets,$bits(reset_targets),UVM_HEX);
    if(hdr_bt) begin
      recorder.record_string("hdr_bt_status",hdr_bt_status.name());
      recorder.record_field("hdr_bt_format",hdr_bt_format,$bits(hdr_bt_format),UVM_HEX);
      recorder.record_field("hdr_bt_command",hdr_bt_command,$bits(hdr_bt_command),UVM_HEX);
      recorder.record_field("hdr_bt_crc32",hdr_bt_crc32,1,UVM_BIN);
      recorder.record_field("hdr_bt_target_clock",hdr_bt_target_clock,1,UVM_BIN);
      recorder.record_field("hdr_bt_delay_bytes",hdr_bt_delay_bytes,32,UVM_DEC);
    end
    recorder.record_string("reason",reason);
  endfunction
  function new(string name="i3c_transfer");
    super.new(name); started=$time;
  endfunction
endclass

class i3c_monitor extends uvm_monitor;
  `uvm_component_utils(i3c_monitor)
  i3c_cfg cfg;
  uvm_analysis_port #(i3c_sample) samples;
  typedef i3c_transfer transfer_t;
  uvm_analysis_port #(transfer_t) transfers,internal_ap;
  uvm_analysis_port #(int unsigned) outstanding_ap;
  bit in_reset=1;
  int unsigned outstanding;
  longint unsigned cycle_count;
  protected transfer_t active_items[$];
  typedef bit [6:0] da_t;
  typedef struct packed {
    logic [63:0] identity;
    bit confirmed,conflict;
  } binding_t;
  protected binding_t bindings[da_t];
  protected logic [63:0] readback[da_t];
  protected bit [2:0] parts[da_t];
  i3c_topology_pkg::topology advertised_topology=new();
  protected logic [7:0] pending_ccc,pending_defining;
  protected bit [127:0] groups[da_t];
  protected logic [7:0] reset_by_address[da_t];
  protected logic [7:0] broadcast_reset;
  function bit lookup_dynamic(input da_t address,output logic [63:0] identity,
                              output bit confirmed);
    identity='x; confirmed=0;
    if(!bindings.exists(address)) return 0;
    identity=bindings[address].identity;
    confirmed=bindings[address].confirmed && !bindings[address].conflict;
    return 1;
  endfunction
  function bit lookup_group(input da_t address,output bit [127:0] members,
                            output bit conflicted);
    members='0; conflicted=0;
    if(!groups.exists(address)) return 0;
    members=groups[address];
    conflicted=bindings.exists(address);
    return 1;
  endfunction

  function void clear_reset_selection();
    reset_by_address.delete();
    broadcast_reset='x;
  endfunction

  function void forget_group_member(input da_t address);
    foreach(groups[k]) begin
      groups[k][address]=0;
      if(!groups[k]) groups.delete(k);
    end
  endfunction

  function void clear_inventory();
    advertised_topology.clear();
    bindings.delete(); readback.delete(); parts.delete(); groups.delete();
    pending_ccc='x; pending_defining='x;
    clear_reset_selection();
  endfunction
  function bit legal_dynamic(da_t addr);
    return addr>=8 && addr<120 && !(addr inside {7'h3e,7'h5e,7'h6e,7'h76});
  endfunction
  function void forget_address(da_t addr);
    bindings.delete(addr); readback.delete(addr); parts.delete(addr);
  endfunction
  function void bind_target(da_t addr,binding_t entry,transfer_t item);
    if(!$isunknown(entry.identity)) foreach(bindings[k]) begin
      if(k!=addr && bindings[k].identity===entry.identity) begin
        entry.conflict=1; bindings[k].conflict=1;
      end
    end
    if(groups.exists(addr)) entry.conflict=1;
    bindings[addr]=entry;
    item.address_conflict=entry.conflict;
    item.target_identity=entry.identity;
    item.identity_confirmed=entry.confirmed && !entry.conflict;
  endfunction
  function void track_identity_readback(transfer_t item,logic [7:0] cmd,da_t addr);
    binding_t entry;
    logic [7:0] bytes_q[$];
    int n;
    n=(cmd==8'h8d) ? 6 : 1;
    if(cmd==8'h8d) begin parts.delete(addr); readback.delete(addr); end
    if(item.malformed || item.header_ack!==1) return;
    if(item.hdr_ddr_phase==i3c_topology_pkg::DDR_CCC_SELECTOR) begin
      if(!item.get_hdr_ddr_ccc_payload(bytes_q,n)) return;
    end else begin
      if(item.words.size()!=n) return;
      if(item.hdr_bt) begin
        if(item.hdr_bt_status!=BT_OK || item.terminated || !item.has_crc) return;
      end else if(item.ninth.size()!=n) return;
      foreach(item.words[i]) begin
        if(!item.hdr_bt && item.ninth[i]!==(i+1<n)) return;
        bytes_q.push_back(item.words[i][7:0]);
      end
    end
    foreach(bytes_q[i]) if($isunknown(bytes_q[i])) return;
    if(!parts.exists(addr)) begin parts[addr]=0; readback[addr]='x; end
    case(cmd)
      8'h8d: for(int j=0;j<6;j++) readback[addr][63-8*j-:8]=bytes_q[j];
      8'h8e: readback[addr][15:8]=bytes_q[0];
      8'h8f: readback[addr][7:0]=bytes_q[0];
    endcase
    parts[addr][cmd-8'h8d]=1;
    if(&parts[addr]) begin
      entry.identity=readback[addr]; entry.confirmed=1;
      entry.conflict=0;
      if(bindings.exists(addr))
        entry.conflict=bindings[addr].conflict ||
          (!$isunknown(bindings[addr].identity) && bindings[addr].identity!==entry.identity);
      bind_target(addr,entry,item);
      parts.delete(addr); readback.delete(addr);
    end
  endfunction
  function void track_segment(transfer_t item);
    logic [7:0] cmd,selector;
    da_t addr,dest;
    binding_t entry;
    if(item.aborted_by_reset || item.target_reset_pattern || item.dead_bus_candidate ||
       item.sdr_error!=i3c_topology_pkg::SDR_ERROR_NONE) return;
    if(item.hdr_bt) begin track_hdr_bt_groups(item); return; end
    if(item.hdr) begin
      if(item.hdr_ddr_phase!=i3c_topology_pkg::DDR_PRIVATE) track_hdr_ddr_ccc(item);
      else if(!$isunknown(item.address)) tag_group(item,item.address[6:0]);
      return;
    end
    cmd=pending_ccc; selector=pending_defining; pending_ccc='x; pending_defining='x;
    if($isunknown(item.header)) return;
    addr=item.header[7:1];
    if(item.header==8'hfc) begin
      if(item.malformed || item.header_ack!==1 || !item.words.size() ||
         !item.ninth.size() || $isunknown(item.words[0][7:0]) ||
         item.ninth[0]!==~^item.words[0][7:0]) return;
      item.observed_ccc=item.words[0][7:0];
      if(item.observed_ccc===i3c_topology_pkg::SETBUSCON && item.words.size()<2) begin
        item.malformed=1; item.reason="SETBUSCON context byte missing"; return;
      end
      if(item.observed_ccc inside {i3c_topology_pkg::DEFTGTS,i3c_topology_pkg::DEFGRPA}) begin
        i3c_topology_pkg::payload_t bytes;
        bit accepted;
        if(item.ninth.size()!=item.words.size()) return;
        foreach(item.words[i]) begin
          if($isunknown(item.words[i][7:0]) || item.ninth[i]!==~^item.words[i][7:0]) begin
            item.malformed=1; item.reason="Topology CCC parity"; return;
          end
          if(i) bytes.push_back(item.words[i][7:0]);
        end
        accepted=item.observed_ccc==i3c_topology_pkg::DEFTGTS ?
          advertised_topology.accept_targets(bytes) : advertised_topology.accept_group(bytes);
        if(!accepted) begin item.malformed=1; item.reason="Invalid topology announcement"; end
        return;
      end
      if(item.observed_ccc inside {8'h90,8'h94,8'h95,i3c_topology_pkg::MLANE_DIRECT,
                                   i3c_topology_pkg::ENDXFER_DIRECT} &&
         item.words.size()==2) begin
        if(item.ninth.size()!=2 || $isunknown(item.words[1][7:0]) ||
           item.ninth[1]!==~^item.words[1][7:0]) return;
        item.observed_defining=item.words[1][7:0];
        if(item.repeated_end) begin
          pending_ccc=item.observed_ccc; pending_defining=item.observed_defining;
        end
        return;
      end
      if(item.observed_ccc inside {8'h2a,8'h9a}) begin
        if(item.words.size()!=2 || item.ninth.size()!=2 ||
           $isunknown(item.words[1][7:0]) ||
           item.ninth[1]!==~^item.words[1][7:0]) return;
        if(item.observed_ccc==8'h2a && item.words[1][7:0] inside {0,1,2}) begin
          broadcast_reset=item.words[1][7:0];
          reset_by_address.delete();
        end else if(item.observed_ccc==8'h9a && item.repeated_end) begin
          pending_ccc=8'h9a; pending_defining=item.words[1][7:0];
        end
        return;
      end
      if(item.observed_ccc==i3c_topology_pkg::MLANE_BCAST) begin
        if(item.words.size() inside {2,3} && item.ninth.size()==item.words.size() &&
           !$isunknown(item.words[1][7:0]) && item.ninth[1]===~^item.words[1][7:0])
          item.observed_defining=item.words[1][7:0];
        return;
      end
      if(item.words.size()!=1) return;
      if(item.observed_ccc==8'h06) clear_inventory();
      else if(item.is_setaasa()) advertised_topology.clear();
      else if(item.observed_ccc inside {8'h07,8'h2c}) begin
        advertised_topology.clear();
        if(item.observed_ccc==8'h07 && item.repeated_end) pending_ccc=7;
        if(item.observed_ccc==8'h2c) groups.delete();
      end
      else if(item.repeated_end && (item.observed_ccc[7] || item.observed_ccc==7))
        pending_ccc=item.observed_ccc;
      return;
    end
    if(!item.restarted) cmd='x;
    item.observed_ccc=cmd;
    if(item.restarted) item.observed_defining=selector;
    if(item.header==8'hfd && cmd===8'h07) begin
      if(item.malformed || item.header_ack!==1 || item.words.size()!=9 ||
         item.ninth.size()!=1 || item.ninth[0]!==0 || (^item.words[8][7:0])!==1) return;
      dest=item.words[8][7:1];
      if(!legal_dynamic(dest)) return;
      for(int j=0;j<8;j++) entry.identity[63-8*j-:8]=item.words[j][7:0];
      if($isunknown(entry.identity)) return;
      entry.confirmed=1; entry.conflict=bindings.exists(dest);
      forget_address(dest); forget_group_member(dest);
      item.assigned_address=dest;
      bind_target(dest,entry,item);
      if(item.repeated_end) pending_ccc=7;
      return;
    end
    if(item.repeated_end && !item.malformed && item.read_en &&
       cmd inside {8'h8b,8'h8c,8'h8d,8'h8e,8'h8f,8'h90,8'h94,8'h95,
                   i3c_topology_pkg::MLANE_DIRECT,i3c_topology_pkg::GETXTIME,
                   i3c_topology_pkg::SETXTIME_DIRECT}) begin
      pending_ccc=cmd; pending_defining=selector;
    end
    if(item.repeated_end && !item.malformed &&
       cmd inside {[8'h82:8'h85],i3c_topology_pkg::SETBRGTGT,i3c_topology_pkg::SETROUTE,8'h9a,8'h9b,8'h9c,
                   i3c_topology_pkg::ENDXFER_DIRECT,
                   i3c_topology_pkg::MLANE_DIRECT}) begin
      pending_ccc=cmd;
      pending_defining=selector;
    end
    if(!(addr inside {[8:119]})) return;
    tag_group(item,addr);
    if(item.header_ack!==1) return;
    if(!item.malformed && !item.read_en) begin
      case(cmd)
        8'h9a: if(!item.words.size() && selector inside {0,1,2} && !item.group_addressed)
          reset_by_address[addr]=selector;
        8'h9b: if(!item.group_addressed && item.words.size()==1 && item.ninth.size()==1 &&
                   !$isunknown(item.words[0][7:0]) && item.words[0][0]===0 &&
                   item.ninth[0]===~^item.words[0][7:0]) begin
          dest=item.words[0][7:1];
          if(legal_dynamic(dest) && dest!=addr && !bindings.exists(dest)) begin
            groups[dest][addr]=1;
            advertised_topology.membership_added(dest);
            item.assigned_group=dest;
          end else item.address_conflict=1;
        end
        8'h9c: if(!item.words.size()) begin
          advertised_topology.membership_reset(addr);
          if(item.group_addressed) groups.delete(addr);
          else forget_group_member(addr);
        end
        default: ;
      endcase
    end
    if(item.group_addressed) return;
    if(bindings.exists(addr)) begin
      item.target_identity=bindings[addr].identity;
      item.address_conflict=bindings[addr].conflict;
      item.identity_confirmed=bindings[addr].confirmed && !item.address_conflict;
    end
    if(cmd inside {8'h87,8'h88} && !item.read_en) begin
      if(item.malformed || item.words.size()!=1 || item.ninth.size()!=1 ||
         $isunknown(item.words[0][7:0]) || item.words[0][0]!==0 ||
         item.ninth[0]!==~^item.words[0][7:0]) return;
      dest=item.words[0][7:1];
      if(!legal_dynamic(dest)) return;
      advertised_topology.clear();
      entry.identity='x; entry.confirmed=0; entry.conflict=0;
      if(cmd==8'h88) begin
        if(bindings.exists(addr)) begin
          entry.identity=bindings[addr].identity;
          entry.conflict=bindings[addr].conflict;
        end
        forget_address(addr);
      end
      if(dest!=addr) begin
        forget_group_member(dest);
        if(cmd==8'h88) foreach(groups[g]) if(groups[g][addr]) begin
          groups[g][addr]=0; groups[g][dest]=1;
        end
      end
      entry.conflict|=bindings.exists(dest); forget_address(dest);
      item.assigned_address=dest;
      bind_target(dest,entry,item);
    end else if(cmd inside {[8'h8d:8'h8f]} && item.read_en && legal_dynamic(addr))
      track_identity_readback(item,cmd,addr);
  endfunction
  function void tag_group(transfer_t item,da_t address);
    if(!groups.exists(address)) return;
    item.group_addressed=1;
    item.observed_group_members=groups[address];
    item.address_conflict=bindings.exists(address);
  endfunction
  protected uvm_phase current_phase;
  function transfer_t begin_transfer(string label);
    transfer_t item;
    item=transfer_t::type_id::create(label);
    item.start_cycle=cycle_count;
    if(!outstanding) current_phase.raise_objection(this,"receiving");
    active_items.push_back(item);
    outstanding=active_items.size(); outstanding_ap.write(outstanding);
    return item;
  endfunction
  virtual function void post_observe(transfer_t item);
  endfunction
  function void publish(transfer_t item);
    int index;
    index=-1;
    foreach(active_items[j]) if(active_items[j]==item) begin index=j; break; end
    if(index<0) return;
    active_items.delete(index);
    item.finished=$time; outstanding=active_items.size();
    if(item.aborted_by_reset) item.reason="reset";
    else if(item.malformed && !item.reason.len()) item.reason="framing";
    if(cfg.track_addresses) track_segment(item);
    internal_ap.write(item);
    post_observe(item);
    if(cfg.trace_en) `uvm_info("OBSERVED",item.convert2string(),UVM_MEDIUM)
    if(cfg.en_monitor_ap) transfers.write(item);
    outstanding_ap.write(outstanding);
    if(!outstanding) current_phase.drop_objection(this,"received");
  endfunction
  function void terminate_partial(bit reset,string reason="framing");
    while(active_items.size()) begin
      transfer_t partial;
      partial=active_items[0]; partial.aborted_by_reset=reset; partial.malformed=!reset; partial.reason=reason;
      publish(partial);
    end
    flush_decoder();
  endfunction
  function new(string name,uvm_component parent);
    super.new(name,parent); transfers=new("transfers",this);
    internal_ap=new("internal_ap",this);
    outstanding_ap=new("outstanding_ap",this); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    current_phase=phase;
    if(cfg.drain_time_ns) phase.phase_done.set_drain_time(this,cfg.drain_time_ns*1ns);
    flush_decoder();
    fork
      collect_samples();
      watch_target_reset();
      watch_hdr_ddr();
      if(cfg.decode_hdr_bt) watch_hdr_bt();
      if(cfg.observe_dead_bus) watch_dead_bus();
    join
  endtask

  task watch_dead_bus();
    forever begin
      realtime requested_at;
      @(negedge cfg.vif.sda_in);
      if(cfg.vif.rst_n!==1 || ddr_mode || bt_mode || sdr_error_detector!=null ||
         cfg.vif.observed_scl!==1 || cfg.vif.sda_in!==0) continue;
      requested_at=$realtime;
      wait(cfg.vif.observed_scl!==1 || cfg.vif.sda_in!==0 || cfg.vif.rst_n!==1);
      if(cfg.vif.rst_n===1 && cfg.vif.observed_scl===0 &&
         $realtime-requested_at>=cfg.dead_bus_threshold) begin
        transfer_t item;
        item=begin_transfer("dead_bus_candidate");
        item.started=time'(requested_at);
        item.dead_bus_candidate=1;
        item.dead_bus_wait_ns=$realtime-requested_at;
        publish(item);
      end
    end
  endtask

  task collect_samples();
    i3c_sample pkt;
    forever begin
      @(cfg.vif.mon);
      cycle_count++;
      if(cfg.vif.mon.rst_n!==1) begin
        if(!in_reset) terminate_partial(1);
        in_reset=1; continue;
      end
      in_reset=0;
      if(cfg.decode_limit && active_items.size() &&
         (sdr_error_detector==null || (frame!=null && frame.sdr_error==i3c_topology_pkg::SDR_ERROR_CE2)) &&
         (frame==null || !(frame.sdr_error inside {i3c_topology_pkg::SDR_ERROR_TE2,
                                                  i3c_topology_pkg::SDR_ERROR_TE4})) &&
         cycle_count-active_items[0].start_cycle>=cfg.decode_limit)
        terminate_partial(0,"timeout");
      pkt=i3c_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.scl=cfg.vif.mon.observed_scl;
      pkt.sda_out=cfg.vif.mon.sda_out;
      pkt.sda_oe=cfg.vif.mon.sda_oe;
      pkt.sda_in=cfg.vif.mon.sda_in;
      decode_step(pkt);
      samples.write(pkt);
    end
  endtask

  transfer_t frame;
  logic last_scl,last_sda;
  logic [7:0] shift;
  logic [9:0] prior_address;
  bit prior_ten;
  int count,octets,segment;
  bit in_daa;
  bit observed_entdaa_session;
  bit observed_sdr_ccc,te2_hold_until_stop;
  i3c_topology_pkg::sdr_exit_detector sdr_error_detector;
  int identity_bits;
  bit entering_hdr,ddr_mode,entering_bt,bt_mode;
  bit ddr_restart_pulse,ddr_ccc_mode,ddr_direct_valid;
  logic [7:0] ddr_ccc_opcode,ddr_ccc_selector;
  realtime ddr_last_transition;
  logic [19:0] symbol;
  int symbol_bits,exit_drops;
  function void flush_decoder();
    clear_inventory();
    flush_frame_decoder();
  endfunction

  function void flush_frame_decoder();
    entering_hdr=0; ddr_mode=0; entering_bt=0; bt_mode=0; symbol_bits=0; exit_drops=0;
    ddr_restart_pulse=0; ddr_ccc_mode=0; ddr_direct_valid=0;
    ddr_ccc_opcode='x; ddr_ccc_selector='x;
    observed_entdaa_session=0; sdr_error_detector=null;
    observed_sdr_ccc=0; te2_hold_until_stop=0;
    in_daa=0; identity_bits=0; frame=null; last_scl=1; last_sda=1; prior_ten=0; segment=0;
  endfunction

  logic [4:0] running_crc;
  `include "i3c_hdr_ddr_monitor.svh"
  bit [1:0] observed_reset_suffix;
  time observed_reset_started;

  function void publish_target_reset();
    transfer_t item;
    bit [127:0] visible;
    logic [7:0] action;
    visible='0;
    if(frame!=null) begin
      if(!frame.hdr && octets && count<=1) frame.repeated_end=1;
      else begin frame.malformed=1; frame.reason="Interrupted by Target Reset Pattern"; end
      publish(frame);
    end
    item=begin_transfer("target_reset");
    item.target_reset_pattern=1;
    advertised_topology.clear();
    item.started=observed_reset_started;
    foreach(bindings[a]) visible[a]=1;
    foreach(groups[g]) visible|=groups[g];
    foreach(reset_by_address[a]) visible[a]=1;
    for(int i=0;i<128;i++) begin
      if(!visible[i]) continue;
      action=reset_by_address.exists(i[6:0])?reset_by_address[i[6:0]]:broadcast_reset;
      if(action!==8'h00) begin
        item.reset_targets[i]=1;
        forget_address(i[6:0]);
        forget_group_member(i[6:0]);
      end
    end
    pending_ccc='x; pending_defining='x;
    clear_reset_selection();
    flush_frame_decoder();
    publish(item);
  endfunction

  task watch_target_reset();
    logic previous_scl,previous_sda;
    int unsigned transitions;
    bit invalid;
    realtime last_edge;
    previous_scl=cfg.vif.observed_scl;
    previous_sda=cfg.vif.sda_in;
    last_edge=$realtime;
    forever begin
      logic scl,sda;
      @(cfg.vif.observed_scl or cfg.vif.sda_in or negedge cfg.vif.rst_n);
      scl=cfg.vif.observed_scl; sda=cfg.vif.sda_in;
      if(cfg.vif.rst_n!==1) begin
        observed_reset_suffix=0; transitions=0; invalid=0;
      end else if(scl!==previous_scl) begin
        if(scl===0) begin
          observed_reset_suffix=0;
          transitions=0;
          invalid=previous_scl!==1 || $isunknown(sda);
        end else observed_reset_suffix=(scl===1 && !invalid && transitions==14 &&
                          sda===1 && $realtime-last_edge>=32ns)?1:0;
        last_edge=$realtime;
      end else if(sda!==previous_sda) begin
        if(scl===0) begin
          if($isunknown({sda,previous_sda}) || $realtime-last_edge<32ns) invalid=1;
          if(!transitions && sda===0) observed_reset_started=$time;
          if((transitions || sda===0) && transitions<15) transitions++;
        end else if(scl===1 && !$isunknown({sda,previous_sda})) begin
          if(sda===0 && observed_reset_suffix==1 && $realtime-last_edge>=32ns)
            observed_reset_suffix=2;
          else begin
            if(sda===1 && observed_reset_suffix==2 && $realtime-last_edge>=32ns)
              publish_target_reset();
            observed_reset_suffix=0;
          end
        end else observed_reset_suffix=0;
        last_edge=$realtime;
      end
      previous_scl=scl; previous_sda=sda;
    end
  endtask

  `include "i3c_hdr_bt_monitor.svh"

  function void start_sdr_error(input i3c_topology_pkg::sdr_error_t fault,input i3c_sample p);
    frame.sdr_error=fault;
    frame.malformed=1;
    frame.reason=fault.name();
    sdr_error_detector=new(p.scl,p.sda_in,$realtime);
  endfunction

  function void decode_step(i3c_sample p);

    bit start_seen,stop_seen,rise;
    logic value;
    if(observed_reset_suffix) return;
    if(sdr_error_detector!=null) begin
      if(sdr_error_detector.observe(p.scl,p.sda_in,$realtime,cfg.sdr_hdr_exit_min_hold))
        frame.sdr_recovery=i3c_topology_pkg::SDR_RECOVERY_HDR_EXIT;
      else if(frame.sdr_error!=i3c_topology_pkg::SDR_ERROR_CE2 &&
              cfg.sdr_idle_recovery_enable && p.scl===1 && p.sda_in===1 &&
              $realtime-sdr_error_detector.last_edge>60us)
        frame.sdr_recovery=i3c_topology_pkg::SDR_RECOVERY_IDLE;
      if(frame.sdr_recovery!=i3c_topology_pkg::SDR_RECOVERY_NONE) begin
        publish(frame);
        pending_ccc='x;
        pending_defining='x;
        clear_reset_selection();
        flush_frame_decoder();
      end
      return;
    end
    if(bt_mode) begin
      if(cfg.decode_hdr_bt) return;
      if(p.scl!==last_scl) exit_drops=0;
      else if(p.scl===0 && last_sda===1 && p.sda_in===0) exit_drops++;
      last_scl=p.scl; last_sda=p.sda_in;
      if(exit_drops>=4) begin
        pending_ccc='x; pending_defining='x;
        flush_frame_decoder(); last_scl=0; last_sda=0;
      end
      return;
    end
    if(entering_bt && p.scl===0) begin
      publish(frame);
      frame=null; entering_bt=0; bt_mode=1; exit_drops=0;
      last_scl=0; last_sda=p.sda_in;
      return;
    end
    if(ddr_mode) return;
    if(entering_hdr && p.scl===0) begin
      publish(frame);
      start_ddr_frame(0);
      entering_hdr=0;
      last_scl=0; last_sda=p.sda_in; ddr_last_transition=$realtime;
      ddr_mode=1; return;
    end
    value=p.sda_in;
    rise=last_scl===0 && p.scl===1;
    start_seen=last_scl===1 && p.scl===1 && last_sda===1 && value===0;
    stop_seen=last_scl===1 && p.scl===1 && last_sda===0 && value===1;
    if(cfg.observe_sdr_target_contention && cfg.vif.mon.target_sda_observe_oe===1) begin
      start_seen=0;
      stop_seen=0;
    end
    last_scl=p.scl; last_sda=value;
    if(frame!=null && frame.sdr_error==i3c_topology_pkg::SDR_ERROR_TE4 && !stop_seen) return;
    if(frame!=null && frame.sdr_error==i3c_topology_pkg::SDR_ERROR_TE2 &&
       !stop_seen && (!start_seen || te2_hold_until_stop)) return;
    // A controller taking an offered continuation low during the ninth
    // clock terminates this read. A later STOP or Sr closes the segment.
    if(start_seen && frame!=null && frame.read_en && !in_daa && octets>1 &&
       count==0 && frame.ninth.size() && frame.ninth[$]===1) begin
      frame.terminated=1;
      return;
    end
    if(start_seen || stop_seen) begin
      if(start_seen && frame==null && !segment) clear_reset_selection();
      if(frame!=null) begin
        frame.repeated_end=start_seen;
        if(frame.sdr_error inside {i3c_topology_pkg::SDR_ERROR_TE2,i3c_topology_pkg::SDR_ERROR_TE6})
          frame.sdr_recovery=start_seen?i3c_topology_pkg::SDR_RECOVERY_RESTART:
                                       i3c_topology_pkg::SDR_RECOVERY_STOP;
        if(frame.sdr_error==i3c_topology_pkg::SDR_ERROR_TE4)
          frame.sdr_recovery=i3c_topology_pkg::SDR_RECOVERY_STOP;
        if(in_daa && frame.header==8'hfd && frame.header_ack===1 &&
           (identity_bits!=64 || frame.words.size()!=9)) begin
          frame.malformed=1; frame.reason="Incomplete ENTDAA arbitration";
        end
        frame.malformed|=!octets || count>1;
        prior_address=frame.address; prior_ten=frame.ten_bit;
        publish(frame); frame=null; segment++;
      end
      identity_bits=0;
      if(stop_seen) begin
        clear_reset_selection();
        pending_ccc='x; pending_defining='x;
        in_daa=0; observed_entdaa_session=0; observed_sdr_ccc=0; prior_ten=0; segment=0;
        return;
      end
      frame=begin_transfer("segment"); frame.segment=segment;
      frame.restarted=segment!=0; count=0; octets=0; shift=0; return;
    end
    if(frame==null || !rise) return;
    if(frame.sdr_error inside {i3c_topology_pkg::SDR_ERROR_TE2,i3c_topology_pkg::SDR_ERROR_TE6}) return;
    if(cfg.observe_sdr_target_contention && !observed_entdaa_session &&
       frame.header_ack===1 && octets>0 && count<8 &&
       cfg.vif.mon.target_sda_observe_oe===1 &&
       !$isunknown(cfg.vif.mon.target_sda_observe_out) && value!==cfg.vif.mon.target_sda_observe_out) begin
      frame.sdr_error=i3c_topology_pkg::SDR_ERROR_TE6;
      frame.malformed=1;
      frame.reason="SDR Target read-data mismatch";
      return;
    end
    if($isunknown(value)) begin frame.malformed=1; frame.reason="unknown SDA sample"; end
    if(in_daa && octets==1 && frame.header==8'hfd && frame.header_ack===1 &&
       identity_bits<64) begin
      shift[7-count]=value; count++; identity_bits++;
      if(count==8) begin frame.words.push_back(shift); count=0; end
      return;
    end
    if(count<8) begin shift[7-count]=value; count++; return; end
    if(!octets) begin
      if(shift!==8'hfd) in_daa=0;
      if(shift===8'hfc) observed_sdr_ccc=0;
      frame.header=shift; frame.read_en=shift[0]; frame.header_ack=!value;
      frame.sdr_ack_ns=$realtime;
      frame.address=shift[7:1];
      frame.ten_bit=0;
      if(frame.ten_bit && shift[0] && prior_ten) frame.address=prior_address;
      if(cfg.observe_sdr_target_errors && observed_entdaa_session && shift!==8'hfd) begin
        frame.sdr_error=i3c_topology_pkg::SDR_ERROR_TE4;
        frame.malformed=1;
        frame.reason="Unexpected repeated header in ENTDAA";
        return;
      end
      if(cfg.observe_sdr_controller_errors && shift===8'hfc && value===1'b1) begin
        start_sdr_error(i3c_topology_pkg::SDR_ERROR_CE2,p);
        return;
      end
      if(cfg.observe_sdr_target_errors && !observed_entdaa_session &&
         i3c_topology_pkg::te0_header(shift)) begin
        start_sdr_error(i3c_topology_pkg::SDR_ERROR_TE0,p);
        return;
      end
    end else if(octets==1 && frame.ten_bit && !frame.read_en) begin
      frame.address={frame.header[2:1],shift}; frame.header_ack&=!value;
    end else begin
      frame.words.push_back(shift); frame.ninth.push_back(value);
      if(octets==1) frame.sdr_first_t_ns=$realtime;
      if(frame.header==8'hfc && octets==1 && frame.header_ack===1) begin
        if(cfg.observe_sdr_target_errors && ($isunknown(shift) || value!==~^shift)) begin
          start_sdr_error(i3c_topology_pkg::SDR_ERROR_TE1,p);
          return;
        end
        if(!$isunknown(shift) && value===~^shift) observed_sdr_ccc=1;
        if(shift===8'h07 && value===~^shift) begin
          in_daa=1;
          observed_entdaa_session=1;
        end
      end
      if(cfg.observe_sdr_target_errors && !frame.read_en && frame.header_ack===1 &&
         ($isunknown(shift) || value!==~^shift)) begin
        frame.sdr_error=i3c_topology_pkg::SDR_ERROR_TE2;
        frame.malformed=1;
        frame.reason="SDR write-data parity";
        te2_hold_until_stop=frame.header===8'hfc ||
                            (observed_sdr_ccc && !cfg.te2_preserve_direct_ccc);
        return;
      end
      if(in_daa && frame.header==8'hfd && octets==1 && (^shift)!==1) begin
        frame.malformed=1; frame.reason="ENTDAA address parity";
      end
      if(cfg.check_sdr_parity && !frame.read_en && value!==~^shift) begin
        frame.malformed=1; frame.reason="SDR write parity";
      end
      if(frame.header==8'hfc && octets==1 && frame.header_ack===1 && value===~^shift) begin
        if(shift===8'h20) entering_hdr=1;
        if(shift===8'h23) entering_bt=1;
      end
    end
    octets++; count=0;
  endfunction
endclass
