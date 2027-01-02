// SPDX-License-Identifier: Apache-2.0

typedef bit [15:0] ddr_ccc_key_t;
typedef struct packed {
  int unsigned bytes;
  bit allow_group;
} ddr_ccc_write_rule_t;
ddr_ccc_write_rule_t hdr_ddr_ccc_writes[ddr_ccc_key_t];
payload_t hdr_ddr_ccc_reads[ddr_ccc_key_t];
int unsigned hdr_ddr_bus_context_data_bytes[octet_t];

function automatic bit register_hdr_ddr_ccc_write(input octet_t opcode,selector,
    input int unsigned bytes,input bit allow_group=0);
  if(opcode==8'h1f || hdr_ccc_prohibited(opcode) || bytes>hdr_ddr_ccc_max_bytes) return 0;
  hdr_ddr_ccc_writes[{opcode,selector}]='{bytes,allow_group};
  return 1;
endfunction

function automatic bit register_hdr_ddr_ccc_read(input octet_t opcode,selector,input payload_t data);
  if(!opcode[7] || hdr_ccc_prohibited(opcode) || !data.size() || data.size()>hdr_ddr_ccc_max_bytes)
    return 0;
  hdr_ddr_ccc_reads[{opcode,selector}]=data;
  return 1;
endfunction

// Return -1 for unsupported and -2 for a CCC with a length derived from its data.
function automatic int hdr_ddr_write_length(input octet_t opcode,selector,input bit group_match);
  ddr_ccc_key_t key;
  key={opcode,selector};
  if(hdr_ddr_ccc_writes.exists(key))
    return !group_match || hdr_ddr_ccc_writes[key].allow_group ? int'(hdr_ddr_ccc_writes[key].bytes) : -1;
  if(opcode inside {MLANE_BCAST,MLANE_DIRECT})
    return mlane_enabled && (!group_match || separate_group_ml)?
           mlane_set_length(selector,group_match):-1;
  if(opcode inside {ENDXFER_BCAST,ENDXFER_DIRECT})
    return supports_endxfer_selector(0,selector)?1:-1;
  if(opcode inside {8'h2a,RSTACT_DIRECT})
    return target_reset_enable && !group_match && rstact_action_supported(selector)?0:-1;
  if(selector) return -1;
  case(opcode)
    8'h00,8'h01,8'h80,8'h81: return 1;
    8'h02,8'h03,8'h04,8'h05,8'h82,8'h83,8'h84,8'h85: return 0;
    8'h09,8'h89: return length_limits_enable?2:-1;
    8'h0a,8'h8a: return length_limits_enable?-2:-1;
    8'h9b: return !group_match && !bridge_enable && !routing_enable &&
                  group_capacity && $countones(group_addresses)<group_capacity ? 1 : -1;
    8'h2c,8'h9c: return !bridge_enable && !routing_enable && group_capacity?0:-1;
    SETXTIME_BCAST,SETXTIME_DIRECT: return timing_control_enable?1:-1;
    DEFTGTS,DEFGRPA,SETBUSCON: return -2;
    SETBRGTGT: return !group_match && bridge_enable?-2:-1;
    SETROUTE: return !group_match && routing_enable?-2:-1;
    default: return -1;
  endcase
endfunction

function automatic packet hdr_ddr_read_reply(input octet_t opcode,selector);
  packet reply;
  ddr_ccc_key_t key;
  key={opcode,selector};
  if(hdr_ddr_ccc_reads.exists(key)) begin
    payload_t data;
    data=hdr_ddr_ccc_reads[key];
    reply=new();
    foreach(data[i]) reply.data.push_back(data[i]);
    return reply;
  end
  case(opcode)
    MLANE_DIRECT: if(can_read_mlane(selector)) reply=read_mlane(selector);
    ENDXFER_DIRECT: if(supports_endxfer_selector(1,selector)) begin
      reply=new();
      reply.data.push_back(selector==ENDXFER_SETUP?staged_setting:active_setting);
    end
    RSTACT_DIRECT: if(target_reset_enable && rstact_read_supported(selector))
      reply=rstact_response(selector);
    GETXTIME: if(timing_control_enable && !selector) reply=timing_response();
    8'h8b,8'h8c: if(length_limits_enable && !selector) begin
      logic [15:0] limit;
      limit=opcode==8'h8c?max_read_length:max_write_length;
      reply=new();
      reply.data.push_back(limit[15:8]);
      reply.data.push_back(limit[7:0]);
      if(opcode==8'h8c && bcr[2]) reply.data.push_back(max_ibi_length);
    end
    8'h8e,8'h8f,GETSTATUS,GETMXDS,GETCAPS: reply=read_target_information(opcode,selector);
    default: ;
  endcase
  return reply;
endfunction

function automatic int hdr_ddr_variable_write_length(input octet_t opcode,const ref bt_bytes_t bytes_q);
  case(opcode)
    8'h0a,8'h8a: return bt_ccc_logical_length(opcode,bytes_q.size());
    DEFTGTS,DEFGRPA: return bt_topology_length(opcode,bytes_q,1);
    SETBRGTGT,SETROUTE: return bt_endpoint_table_length(bytes_q,1);
    SETBUSCON: begin
      if(!bytes_q.size() || !valid_basic_bus_context(bytes_q[0])) return -1;
      if(hdr_ddr_bus_context_data_bytes.exists(octet_t'(bytes_q[0])))
        return 1+int'(hdr_ddr_bus_context_data_bytes[octet_t'(bytes_q[0])]);
      return 1;
    end
    default: return -1;
  endcase
endfunction

function automatic void apply_hdr_ddr_ccc_write(input packet notice,input octet_t opcode,selector,
    input bit broadcast,input address_t address);
  if(hdr_ddr_ccc_writes.exists({opcode,selector})) return;
  case(opcode)
    MLANE_BCAST,MLANE_DIRECT: begin
      logic [7:0] format;
      format=notice.data.size()?notice.data[0][7:0]:8'h00;
      if(!apply_mlane_format(broadcast,!broadcast && group_addresses[address],address,selector,format))
        notice.code=2;
    end
    8'h00,8'h01,8'h80,8'h81: begin
      if(notice.data[0][7:0]&8'hf4) notice.code=2;
      else apply_target_event_mask(notice.data[0][7:0],!opcode[0]);
    end
    8'h02,8'h03,8'h04,8'h05,8'h82,8'h83,8'h84,8'h85: apply_activity_hint(2'(opcode[6:0]-7'h02));
    8'h09,8'h0a,8'h89,8'h8a: begin
      packet settings;
      settings=new notice;
      settings.meta=32'(opcode);
      if(broadcast) settings.data.push_front(opcode);
      apply_length_limit(settings,broadcast);
      notice.code=settings.code;
    end
    ENDXFER_BCAST,ENDXFER_DIRECT: apply_endxfer_write(notice,selector,notice.data[0][7:0]);
    8'h2a,RSTACT_DIRECT: begin
      reset_action=selector;
      reset_action_valid=1;
      reset_escalation=0;
    end
    8'h9b: begin
      if(!valid_group_assignment(notice.data[0][7:0])) notice.code=2;
      else begin
        add_group_assignment(notice.data[0][7:1]);
        advertised_topology.membership_added(notice.data[0][7:1]);
      end
    end
    8'h9c: begin
      clear_group_assignments(group_addresses[address],address);
      advertised_topology.membership_reset(address);
    end
    8'h2c: begin clear_group_assignments(0,0); advertised_topology.clear(); end
    SETBRGTGT,SETROUTE: begin
      packet settings;
      settings=new notice;
      settings.meta=32'(opcode);
      if(opcode==SETBRGTGT) apply_bridge_targets(settings);
      else apply_routes(settings);
      notice.code=settings.code;
    end
    DEFTGTS,DEFGRPA: if(capture_topology || controller_pass_back_enabled() ||
                       (controller_capable() && role_precr_enable)) begin
      packet topology_notice;
      topology_notice=new notice;
      topology_notice.data.push_front(opcode);
      receive_topology(topology_notice);
      notice.code=topology_notice.code;
    end
    SETBUSCON: if(supported_bus_contexts[notice.data[0][7:0]])
      active_bus_contexts[notice.data[0][7:0]]=1;
    SETXTIME_BCAST,SETXTIME_DIRECT: begin
      if(!valid_timing_subcommand(notice.data[0][7:0])) notice.code=2;
      else apply_exchange_timing(notice.data[0][7:0]);
    end
    default: ;
  endcase
endfunction

task automatic receive_hdr_ddr_ccc_segment(input logic [19:0] cmd,
    ref bit ccc_mode,direct_valid,ref octet_t direct_opcode,direct_selector);
  packet notice,reply,reply_words;
  logic first,second;
  address_t address;
  octet_t opcode,selector;
  bit broadcast,rd,group_match,accepted,continuation;
  int length;
  int unsigned max_words;
  bt_bytes_t bytes_q;
  broadcast=cmd[17]===1'b0 && cmd[9:3]===7'h7e;
  if(broadcast) direct_valid=0;
  if($isunknown(cmd) || cmd[19:18]!==2'b01 || cmd[1:0]!==ddr_parity(cmd[17:2]) || !cmd[0]) return;
  address=cmd[9:3];
  rd=cmd[17];
  group_match=assigned && group_capacity && group_addresses[address];
  if(!broadcast && !(direct_valid && assigned && (address==dynamic_addr || (!rd && group_match)))) return;

  max_words=1+hdr_ddr_ccc_max_bytes/2+hdr_ddr_ccc_max_bytes%2;
  continuation=ccc_mode;
  accepted=1;
  length=-1;
  if(broadcast) begin
    ccc_mode=1;
  end else begin
    opcode=direct_opcode;
    selector=direct_selector;
    if(rd) begin
      reply=hdr_ddr_read_reply(opcode,selector);
      accepted=reply!=null && reply.data.size()!=0 && reply.data.size()<=hdr_ddr_ccc_max_bytes;
    end else begin
      length=hdr_ddr_write_length(opcode,selector,group_match);
      accepted=length!=-1;
    end
    if(reject_next) begin
      accepted=0;
      reject_next=0;
    end
  end

  notice=new();
  notice.address=address;
  notice.write=!rd;
  notice.id=32'(cmd[17:2]);
  edge_bit(0,0,first);
  accepted=accepted && first===1'b1;
  edge_bit(accepted,0,second);
  if(!broadcast) begin
    notice.meta=32'h20000100 | 32'(opcode);
    notice.side.push_back(selector);
    notice.side.push_back(int'(DDR_CCC_SELECTOR));
  end else notice.meta=32'h20000100;
  if(!accepted || second!==1'b0) begin
    notice.code=6;
    if(!broadcast) notify_request(notice);
    return;
  end

  if(rd) begin
    reply_words=new();
    for(int i=0;i<reply.data.size();i+=2) begin
      logic [7:0] low_byte;
      low_byte=i+1<reply.data.size()?reply.data[i+1][7:0]:8'h00;
      reply_words.data.push_back({16'b0,reply.data[i][7:0],low_byte});
    end
    hdr_target_data(notice,reply_words,cmd[17:2],0);
    length=reply.data.size();
  end else begin
    hdr_target_data(notice,null,cmd[17:2],
        !broadcast && active_setting_valid && !active_setting[5],max_words);
  end

  foreach(notice.data[i]) begin
    bytes_q.push_back(notice.data[i][15:8]);
    bytes_q.push_back(notice.data[i][7:0]);
  end
  notice.data.delete();
  if(broadcast && bytes_q.size()>=2) begin
    opcode=bytes_q.pop_front();
    selector=bytes_q.pop_front();
    notice.meta|=32'(opcode);
    notice.side.push_back(selector);
    notice.side.push_back(opcode==8'h1f?int'(DDR_CCC_END):int'(DDR_CCC_INDICATOR));
    if(hdr_ccc_prohibited(opcode)) begin
      if(!notice.code) notice.code=2;
    end else if(opcode==8'h1f) begin
      if(!notice.code && continuation && !selector && !bytes_q.size()) ccc_mode=0;
      else if(!notice.code) notice.code=2;
      length=0;
    end else if(opcode[7]) begin
      if(!notice.code && !bytes_q.size()) begin
        direct_valid=1;
        direct_opcode=opcode;
        direct_selector=selector;
      end else if(!notice.code) notice.code=2;
      length=0;
    end else length=hdr_ddr_write_length(opcode,selector,0);
  end

  if(!notice.code) begin
    int wire_length;
    if(length==-2) length=hdr_ddr_variable_write_length(opcode,bytes_q);
    wire_length=length+length%2;
    if(!broadcast && !rd && length==0) wire_length=2;
    if(length<0 || length>int'(hdr_ddr_ccc_max_bytes) || bytes_q.size()!=wire_length)
      notice.code=2;
    else for(int i=length;i<wire_length;i++) if(bytes_q[i]!==8'h00) notice.code=2;
    if(!notice.code) for(int i=0;i<length;i++) notice.data.push_back(bytes_q[i]);
  end
  notice.count=notice.data.size();
  if(!notice.code && !rd && opcode!=8'h1f && !(broadcast && opcode[7]))
    apply_hdr_ddr_ccc_write(notice,opcode,selector,broadcast,address);
  if(!notice.code && rd) begin
    if(opcode==GETXTIME) timing_counter_overflow=0;
    if(opcode==RSTACT_DIRECT) reset_escalation=0;
    if(opcode==GETSTATUS && !selector) status_protocol_error=0;
  end
  notify_request(notice);
endtask

task automatic receive_hdr_ddr_cccs();
  bit ccc_mode,direct_valid,restart;
  octet_t direct_opcode,direct_selector;
  forever begin
    fork begin
      fork
        begin
          logic [19:0] cmd;
          for(int i=19;i>=0;i--) edge_bit(0,0,cmd[i]);
          if(ccc_mode || (cmd[17]===1'b0 && cmd[9:3]===7'h7e))
            receive_hdr_ddr_ccc_segment(cmd,ccc_mode,direct_valid,direct_opcode,direct_selector);
          else hdr_target(1,cmd);
          wait(1'b0);
        end
        wait_hdr_boundary(restart,hdr_ddr_boundary_min_hold);
      join_any
      disable fork;
    end join
    sda_oe=0;
    if(!restart) begin
      wait(scl===1 && sda===1);
      return;
    end
    wait(scl===0);
  end
endtask
