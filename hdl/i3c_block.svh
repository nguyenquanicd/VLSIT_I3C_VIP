// SPDX-License-Identifier: Apache-2.0


task automatic transfer_block_once(
  input int unsigned addr, read_en, broadcast,
  inout logic [31:0] words[$],
  input logic [31:0] masks[$],
  output logic [31:0] responses[$],
  output int unsigned status
);
  status=0; responses.delete();
  begin : execute_block
  logic ack,tbit;
  bit mismatch;
  bit [6:0] target;
  if(addr>127 || (broadcast && read_en) || !words.size()) begin status=1; return; end
  target=broadcast?7'h7e:addr[6:0];
  if(sda_in!==1) begin status=3; return; end
  sda_out=0; sda_oe=1; tick(); scl=0;
  sdr_checked_byte({target,read_en[0]},0,0,mismatch);
  if(mismatch) begin status=SDR_CE1_STATUS; stop_bus(); return; end
  sample_sdr_header_ack(ack);
  if(target==7'h7e && !read_en && ack!==0) begin
    status=2;
    finish_broadcast_nack(ack);
    return;
  end
  if(ack!==0) status=2;
  else if(!read_en) begin
    foreach(words[i]) begin
      sdr_checked_byte(words[i][7:0],1,1,mismatch);
      if(mismatch) begin status=SDR_CE1_STATUS; stop_bus(); return; end
    end
  end else begin
    foreach(words[i]) begin
      words[i]=0;
      for(int j=7;j>=0;j--) begin tick(); scl=1; tick(); words[i][j]=sda_in; scl=0; end
      tick(); scl=1; tick(); tbit=sda_in; responses.push_back(words[i]);
      if(tbit!==1 || i==words.size()-1) begin
        sda_oe=1; sda_out=0; tick();
        mismatch=sdr_ce1_mismatch(0);
        scl=0;
        if(mismatch) begin status=SDR_CE1_STATUS; stop_bus(); return; end
        break;
      end
      scl=0;
    end
  end
  sda_out=0; sda_oe=1; tick(); scl=1; tick(); sda_oe=0; tick();
  end
endtask

task automatic transfer_block(
    input int unsigned addr,read_en,broadcast,
    inout logic [31:0] words[$],
    input logic [31:0] masks[$],
    output logic [31:0] responses[$],
    output int unsigned status);
  logic [31:0] original[$];
  original=words;
  transfer_block_once(addr,read_en,broadcast,words,masks,responses,status);
  if(status==SDR_CE1_STATUS && rst_n===1 && observed_scl===1 && sda_in===1) begin
    words=original;
    transfer_block_once(addr,read_en,broadcast,words,masks,responses,status);
  end
  if(status==SDR_CE1_STATUS) begin
    words=original;
    responses.delete();
  end
endtask


task automatic sample_sdr_header_ack(output logic ack_level);
  sda_oe=0; tick(); scl=1; tick(); ack_level=sda_in; scl=0;
endtask

task automatic begin_sdr_header();
  sda_oe=0; tick(); scl=1; tick(); sda_out=0; sda_oe=1; tick(); scl=0;
endtask

task automatic header_level(input bit [7:0] h,output logic ack_level);
  begin_sdr_header();
  for(int i=7;i>=0;i--) sdr(h[i],0);
  sample_sdr_header_ack(ack_level);
endtask

task automatic checked_sdr_header(input bit [7:0] header,output logic ack_level,output bit mismatch);
  begin_sdr_header();
  sdr_checked_byte(header,0,0,mismatch);
  if(mismatch) ack_level='x;
  else sample_sdr_header_ack(ack_level);
endtask

// CE2 applies only to a resolved NACK on the SDR broadcast header.
time ce2_exit_hold=40ns;
task automatic finish_broadcast_nack(input logic ack_level);
  if(ack_level===1'b1) hdr_exit(ce2_exit_hold);
  else stop_bus();
endtask
task automatic start_header(input bit [7:0] h, output bit ack);
  logic ack_level;
  header_level(h,ack_level);
  ack=ack_level===0;
endtask
task automatic stop_bus(input bit settle=1);
  sda_oe=1; sda_out=0; tick(); scl=1; tick(); sda_oe=0;
  if(settle) tick();
endtask
bit [7:0] capabilities[bit[6:0]];
byte unsigned active_endxfer[bit[6:0]];
bit [127:0] group_members[bit [6:0]];

function automatic bit [127:0] group_address_mask();
  bit [127:0] mask;
  mask='0;
  foreach(group_members[a]) if(group_members[a]) mask[a]=1;
  return mask;
endfunction

function automatic void forget_group_member(input bit [6:0] address);
  foreach(group_members[a]) begin
    group_members[a][address]=0;
    if(!group_members[a]) group_members.delete(a);
  end
endfunction
function automatic void forget_target(input bit [6:0] addr);
  capabilities.delete(addr); active_endxfer.delete(addr);
endfunction
always @(negedge rst_n) begin
  capabilities.delete(); active_endxfer.delete(); group_members.delete();
end
task automatic ccc_write(input bit [7:0] cmd,input bit [6:0] dest,
                         input bit [7:0] payload[$],output bit ack);
  logic broadcast_ack;
  ack=0;
  for(int attempt=0;attempt<2;attempt++) begin
    bit mismatch;
    logic target_ack;
    checked_sdr_header(8'hfc,broadcast_ack,mismatch);
    if(!mismatch && broadcast_ack!==0) begin
      finish_broadcast_nack(broadcast_ack);
      return;
    end
    if(!mismatch) sdr_checked_byte(cmd,1,1,mismatch);
    if(!mismatch && cmd[7]) begin
      checked_sdr_header({dest,1'b0},target_ack,mismatch);
      if(!mismatch && target_ack!==0) begin stop_bus(); return; end
    end
    if(!mismatch) foreach(payload[i]) begin
      sdr_checked_byte(payload[i],1,1,mismatch);
      if(mismatch) break;
    end
    stop_bus();
    if(!mismatch) begin ack=1; break; end
    if(rst_n!==1 || observed_scl!==1 || sda_in!==1) return;
  end
  if(ack && cmd==8'h06) begin
    capabilities.delete(); active_endxfer.delete(); group_members.delete();
  end
  if(ack && cmd==8'h2c) group_members.delete();
  if(ack && cmd==8'h9c) begin
    if(group_members.exists(dest)) group_members.delete(dest);
    else forget_group_member(dest);
  end
  if(ack && cmd==8'h9b && payload.size()==1 && !payload[0][0] &&
     legal_da(payload[0][7:1]) && payload[0][7:1]!=dest)
    group_members[payload[0][7:1]][dest]=1;
  if(ack && (cmd inside {8'h87,8'h88}) && payload.size()) begin
    forget_target(dest); forget_target(payload[0][7:1]);
    if(cmd==8'h88) foreach(group_members[a]) if(group_members[a][dest]) begin
      group_members[a][dest]=0;
      group_members[a][payload[0][7:1]]=1;
    end
  end
endtask
task automatic set_bridge_targets(input logic [6:0] bridge,input bridge_targets_t targets,
                                  output int unsigned status);
  payload_t bytes;
  bit ack;
  status=1;
  if(rst_n!==1 || !valid_bridge_targets(bridge,targets) || group_members.exists(bridge)) return;
  bytes.push_back(8'(targets.size()));
  foreach(targets[i]) begin
    bytes.push_back({targets[i].dynamic_addr,1'b0});
    bytes.push_back(targets[i].endpoint_id[15:8]);
    bytes.push_back(targets[i].endpoint_id[7:0]);
  end
  ccc_write(SETBRGTGT,bridge,bytes,ack);
  status=ack?0:2;
endtask

task automatic set_routes(input logic [6:0] manager,input routing_entries_t routes,
                          output int unsigned status);
  payload_t bytes;
  bit ack;
  status=1;
  if(rst_n!==1 || !valid_routes(manager,routes) || group_members.exists(manager)) return;
  foreach(routes[i]) if(group_members.exists(routes[i].dynamic_addr)) return;
  bytes.push_back(8'(routes.size()));
  foreach(routes[i]) begin
    bytes.push_back({routes[i].dynamic_addr,1'b0});
    bytes.push_back(routes[i].route_id);
    bytes.push_back(routes[i].start_count);
  end
  ccc_write(SETROUTE,manager,bytes,ack);
  status=ack?0:2;
endtask

// Send one SDR bus context announcement. Call again to layer another context.
task automatic set_bus_context(input logic [7:0] bus_context,
                               input bit [7:0] context_data[$],output bit ack);
  bit [7:0] payload[$];
  ack=0;
  // A version announcement from an I3C Basic controller must set bit 4.
  if(!valid_basic_bus_context(bus_context)) return;
  payload=context_data;
  payload.push_front(bus_context);
  ccc_write(SETBUSCON,7'h7e,payload,ack);
endtask

function automatic bit legal_da(input bit [6:0] a);
  return a>=8 && a<120 && !(a inside {7'h3e,7'h5e,7'h6e,7'h76});
endfunction

task automatic daa_rounds(input bit [6:0] addresses[$],
    ref logic [63:0] identities[$],ref bit [127:0] reserved,output int unsigned status);
  logic ack_level;
  logic [63:0] identity;
  bit [7:0] v;
  v=8'h07;
  for(int i=7;i>=0;i--) sdr(v[i],1);
  sdr(~^v,1);
  // An exact fill leaves the presence of further devices undetermined.
  status=8;
  foreach(addresses[i]) begin
    header_level(8'hfd,ack_level);
    if(ack_level!==0) begin status=ack_level===1?0:5; break; end
    for(int k=63;k>=0;k--) begin
      tick(); scl=1; tick(); identity[k]=sda_in; scl=0;
    end
    // Claim before presenting the address. Cancellation during its ACK
    // cannot safely return this candidate to the free pool.
    reserved[addresses[i]]=1;
    forget_target(addresses[i]);
    v={addresses[i],~^addresses[i]};
    for(int k=7;k>=0;k--) sdr(v[k],0);
    sda_oe=0; tick(); scl=1; tick(); ack_level=sda_in; scl=0;
    if(ack_level!==0) begin
      if(ack_level===1) reserved[addresses[i]]=0;
      status=$isunknown(ack_level)?5:2; break;
    end
    identities.push_back(identity);
    if($isunknown(identity)) begin status=4; break; end
  end
  stop_bus();
endtask

task automatic daa_discover(input bit [6:0] addresses[$],input bit [127:0] occupied,
    output logic [63:0] identities[$],output int unsigned status);
  logic ack_level;
  bit [127:0] reserved;
  bit [127:0] used;
  reserved=occupied|group_address_mask();
  identities.delete(); used=reserved; status=1;
  if(!addresses.size()) return;
  foreach(addresses[i]) begin
    if(!legal_da(addresses[i]) || used[addresses[i]]) return;
    used[addresses[i]]=1;
  end
  if(sda_in!==1 || scl!==1) begin status=3; return; end
  header_level(8'hfc,ack_level);
  if(ack_level!==0) begin status=2; finish_broadcast_nack(ack_level); return; end
  daa_rounds(addresses,identities,reserved,status);
endtask

task automatic assign_addresses(input bit [6:0] addresses[$],
                                output logic [63:0] identities[$]);
  int unsigned status;
  daa_discover(addresses,'0,identities,status);
endtask

task automatic ccc_identity(input bit [6:0] dest,
    output logic [63:0] identity,output int unsigned status);
  identity='x; status=1;
  if(!legal_da(dest)) return;
  if(sda_in!==1 || scl!==1) begin status=3; return; end
  for(int c=0;c<3;c++) begin
    logic [7:0] bytes_q[$];
    int size,high_bit;
    size=c==0?6:1;
    high_bit=c==0?63:(c==1?15:7);
    ccc_read_bytes(8'(8'h8d+c),dest,size,size,bytes_q,status);
    if(status) begin
      if(status==5) status=2;
      return;
    end
    foreach(bytes_q[i]) identity[high_bit-8*i-:8]=bytes_q[i];
  end
endtask

task automatic read_sdr_ccc_response(input int unsigned minimum,maximum,
    output logic [7:0] payload[$],output int unsigned status,
    input mlane_sdr_capture lane_capture,input bit allow_controller_end,
    input bit [31:0] valid_lengths=0);
  logic tbit;
  logic [7:0] received;
  payload.delete();
  status=4;
  for(int i=0;i<maximum;i++) begin
    for(int k=7;k>=0;k--) begin
      tick(); scl=1; tick(); received[k]=sda_in;
      if(lane_capture!=null && i==0)
        for(int lane=1;lane<=3;lane++) lane_capture.lane_data[lane][k]=hdr_bt_sda_in[lane];
      scl=0;
    end
    tick(); scl=1; tick(); tbit=sda_in;
    if(lane_capture!=null && i==0) lane_capture.lane_t=hdr_bt_sda_in;
    if(i+1==maximum || tbit!==1 || $isunknown(received)) begin
      sda_out=0; sda_oe=1; tick();
      if(sdr_ce1_mismatch(0)) begin
        status=SDR_CE1_STATUS;
        scl=0;
        break;
      end
    end
    scl=0;
    if($isunknown({received,tbit})) break;
    payload.push_back(received);
    if(tbit===0 || (allow_controller_end && i+1==maximum)) begin
      if(payload.size()>=minimum && (!valid_lengths ||
         (payload.size()<32 && valid_lengths[payload.size()]))) status=0;
      break;
    end
  end
  if(status) payload.delete();
endtask

task automatic start_sdr_ccc(input bit [7:0] command,input bit include_defining,
    input byte unsigned defining,output logic broadcast_ack,output bit mismatch);
  checked_sdr_header(8'hfc,broadcast_ack,mismatch);
  if(mismatch) begin stop_bus(); return; end
  if(broadcast_ack!==0) begin finish_broadcast_nack(broadcast_ack); return; end
  sdr_checked_byte(command,1,1,mismatch);
  if(!mismatch && include_defining) sdr_checked_byte(defining,1,1,mismatch);
  if(mismatch) stop_bus();
endtask

// CE0 retries the whole CCC once after STOP. A selector NACK uses its own policy.
task automatic ccc_read_bytes(input bit [7:0] command,input bit [6:0] dest,
    input int unsigned minimum,maximum,output logic [7:0] payload[$],output int unsigned status,
    input bit include_defining=0,input byte unsigned defining=0,input bit retry_target=0,
    input mlane_sdr_capture lane_capture=null,input bit allow_controller_end=0,
    input bit [31:0] valid_lengths=0,input bit retry_malformed=1);
  logic ack_level;
  status=1;
  payload.delete();
  if(lane_capture!=null) begin
    lane_capture.lane_data='x;
    lane_capture.lane_t='x;
  end
  if(!legal_da(dest) || !minimum || maximum<minimum) return;
  for(int attempt=0;attempt<=int'(retry_malformed);attempt++) begin
    bit mismatch;
    if(rst_n!==1) begin status=6; return; end
    if(sda_in!==1 || scl!==1) begin status=3; return; end
    if(attempt && lane_capture!=null) begin
      lane_capture.lane_data='x;
      lane_capture.lane_t='x;
    end
    start_sdr_ccc(command,include_defining,defining,ack_level,mismatch);
    if(mismatch) begin status=SDR_CE1_STATUS; continue; end
    if(ack_level!==0) begin status=ack_level===1?(retry_target?11:2):5; return; end
    checked_sdr_header({dest,1'b1},ack_level,mismatch);
    if(!mismatch && retry_target && ack_level===1)
      checked_sdr_header({dest,1'b1},ack_level,mismatch);
    if(mismatch) begin status=SDR_CE1_STATUS; stop_bus(); continue; end
    if(ack_level!==0) begin
      status=ack_level===1?2:5;
      stop_bus();
      return;
    end
    read_sdr_ccc_response(minimum,maximum,payload,status,lane_capture,allow_controller_end,valid_lengths);
    stop_bus();
    if(status!=4 && status!=SDR_CE1_STATUS) return;
  end
endtask

task automatic set_vendor_test_mode(input bit enable_test_mode,output bit ack);
  payload_t mode_data;
  ack=0;
  if(rst_n!==1) return;
  mode_data.push_back({7'b0,enable_test_mode});
  ccc_write(ENTTM,7'h7e,mode_data,ack);
endtask

task automatic read_test_pattern(input address_t dest,input int unsigned byte_count,
                                output logic [31:0] pattern,output int unsigned status);
  logic [7:0] response[$];
  pattern=0; status=1;
  if(rst_n!==1 || !(byte_count inside {[1:4]}) || group_members.exists(dest)) return;
  ccc_read_bytes(GETCAPS,dest,byte_count,byte_count,response,status,1,TESTPAT,0,null,1);
  if(status) return;
  foreach(response[i]) begin
    pattern[31-8*i-:8]=response[i];
    if(response[i]!==FIXED_TEST_PATTERN[31-8*i-:8]) status=6;
  end
endtask

task automatic read_virtual_caps(input bit [6:0] dest,output virtual_caps_t caps,
                                 output int unsigned status);
  logic [7:0] response[$];
  caps='0; status=1;
  if(rst_n!==1 || group_members.exists(dest)) return;
  ccc_read_bytes(GETCAPS,dest,1,2,response,status,1,VTCAPS);
  if(!decode_virtual_caps(response,caps) && !status) status=4;
endtask

task automatic set_exchange_timing(input bit broadcast,input address_t address,
                                   input octet_t subcommand,output bit ack);
  ack=0;
  if(!valid_timing_subcommand(subcommand) ||
     (!broadcast && !legal_da(address))) return;
  if(!broadcast && group_members.exists(address)) begin
    bit supported;
    exchange_timing_group_supported(address,subcommand,supported);
    if(!supported) return;
  end
  ccc_write(broadcast?SETXTIME_BCAST:SETXTIME_DIRECT,address,{subcommand},ack);
endtask

task automatic get_exchange_timing(input address_t address,output logic [7:0] bytes_q[$],
                                   output int unsigned status);
  bytes_q.delete(); status=1;
  if(group_members.exists(address)) return;
  ccc_read_bytes(GETXTIME,address,4,4,bytes_q,status);
endtask

task automatic discover_exchange_timing(input address_t address,
    output exchange_timing_profile_t profile,output int unsigned status);
  logic [7:0] caps[$],timing_bytes[$];
  profile='0;
  status=1;
  if(rst_n!==1 || !legal_da(address) || group_members.exists(address)) return;
  ccc_read_bytes(GETCAPS,address,1,4,caps,status);
  if(status!=0 && status!=2) return;
  if(!status && caps.size()>=2 && caps[1][3:0]>=4'h2 &&
     (caps.size()<3 || !caps[2][7])) begin
    status=8;
    return;
  end
  get_exchange_timing(address,timing_bytes,status);
  if(!status && !decode_exchange_timing({timing_bytes[0],timing_bytes[1],
                                       timing_bytes[2],timing_bytes[3]},profile)) status=5;
endtask

task automatic exchange_timing_group_supported(input address_t group_address,
    input octet_t subcommand,output bit supported);
  bit [127:0] members;
  supported=0;
  if(!group_members.exists(group_address)) return;
  members=group_members[group_address];
  if(!members) return;
  for(int i=0;i<128;i++) if(members[i]) begin
    exchange_timing_profile_t profile;
    int unsigned status;
    discover_exchange_timing(i[6:0],profile,status);
    if(status || (subcommand==TIMING_MODE0 && !profile.mode0_supported)) return;
  end
  supported=1;
endtask

task automatic rstact_read(input bit [6:0] dest,input byte unsigned selector,
                            output logic [7:0] value,output int unsigned status);
  logic [7:0] result[$];
  value='x;
  status=1;
  if(!(selector inside {8'h00,8'h01,8'h02,8'h81,8'h82,VIRTUAL_DETECT,VIRTUAL_INDICATION})) return;
  ccc_read_bytes(8'h9a,dest,1,1,result,status,1,selector);
  if(!status) value=result[0];
endtask

task automatic set_virtual_detect(input address_t dest,input bit enable_flag,output bit ack);
  ack=0;
  if(rst_n!==1 || !legal_da(dest) || group_members.exists(dest)) return;
  ccc_write(RSTACT_DIRECT,dest,{enable_flag?VIRTUAL_DETECT:8'h00},ack);
endtask

task automatic get_status(input bit [6:0] dest,
    output logic [15:0] status_word,output int unsigned status);
  logic [7:0] bytes_q[$];
  status_word='x;
  ccc_read_bytes(8'h90,dest,2,2,bytes_q,status);
  if(!status) status_word={bytes_q[0],bytes_q[1]};
endtask

task automatic length_limit(input bit query,read_limit,broadcast,
    input bit [6:0] dest,input logic [15:0] length,input bit include_ibi,
    input logic [7:0] ibi_length,output logic [15:0] reported_length,
    output logic [7:0] reported_ibi,output bit has_ibi,output int unsigned status);
  logic [7:0] response[$];
  bit [7:0] payload[$],command;
  bit ack;
  reported_length='x; reported_ibi='x; has_ibi=0; status=1;
  if((query && broadcast) || (!broadcast && !legal_da(dest))) return;
  if(query) begin
    command=read_limit?8'h8c:8'h8b;
    ccc_read_bytes(command,dest,2,read_limit?3:2,response,status);
    if(!status) begin
      reported_length={response[0],response[1]};
      has_ibi=response.size()==3;
      if(has_ibi) reported_ibi=response[2];
    end
  end else begin
    if($isunknown(length) || (!length && !(read_limit && include_ibi)) ||
       (include_ibi && (!read_limit || $isunknown(ibi_length)))) return;
    if(sda_in!==1 || scl!==1) begin status=3; return; end
    command=read_limit?8'h8a:8'h89;
    if(broadcast) command[7]=0;
    payload='{length[15:8],length[7:0]};
    if(include_ibi) payload.push_back(ibi_length);
    ccc_write(command,dest,payload,ack);
    status=ack?0:2;
  end
endtask

task automatic set_dynamic(input bit from_static,input bit [6:0] dest,new_addr,
    input bit [127:0] occupied,output int unsigned status);
  bit [7:0] payload[$];
  bit ack;
  status=1;
  if(!legal_da(new_addr) || group_members.exists(new_addr) || (occupied[new_addr] && new_addr!=dest) ||
     (from_static ? (dest<8 || dest>=120) : !legal_da(dest))) return;
  if(sda_in!==1 || scl!==1) begin status=3; return; end
  payload.push_back({new_addr,1'b0});
  ccc_write(from_static?8'h87:8'h88,dest,payload,ack);
  status=ack?0:2;
endtask

// Supply pre-encoded HDR-DDR words including preamble and parity.
task automatic hdr_ddr_edges(input bit bits_out[$],input int unsigned read_edges,
                             output logic bits_in[$]);
  bits_in.delete(); sda_oe=1;
  foreach(bits_out[i]) begin sda_out=bits_out[i]; tick(); scl=!scl; tick(); end
  sda_oe=0;
  repeat(read_edges) begin tick(); scl=!scl; tick(); bits_in.push_back(sda_in); end
endtask


function automatic bit [1:0] hdr_parity(input bit [15:0] w);
  return {^(w&16'haaaa),~^(w&16'h5555)};
endfunction
function automatic bit [4:0] hdr_crc(input bit [4:0] initial_crc,input bit [15:0] w);
  bit [4:0] crc;
  bit fb;
  crc=initial_crc;
  for(int j=15;j>=0;j--) begin
    fb=crc[4]^w[j]; crc<<=1; if(fb) crc^=5'h05;
  end
  return crc;
endfunction
task automatic hdr_encode(input byte unsigned opcode,input bit[6:0] address,
    input bit[15:0] data[$],input bit[1:0] preambles[$],output bit edges[$]);
  bit [15:0] w;
  bit [19:0] symbol;
  bit [11:0] trailer;
  bit [4:0] crc;
  edges.delete(); crc=31;
  if(!data.size() || preambles.size()!=data.size()) $fatal(1,"HDR length");
  w={opcode,address,1'b0}; w[0]=^(w&16'h5554);
  for(int i=0;i<=data.size();i++) begin
    if(i>0) begin
      if(!preambles[i-1][1]) $fatal(1,"HDR data preamble");
      w=data[i-1];
    end
    symbol={i==0?2'b01:preambles[i-1],w,hdr_parity(w)};
    for(int j=19;j>=0;j--) edges.push_back(symbol[j]);
    crc=hdr_crc(crc,w);
  end
  trailer={2'b01,4'hc,crc,1'b1};
  for(int j=11;j>=0;j--) edges.push_back(trailer[j]);
endtask
task automatic hdr_decode(input bit edges[$],output bit [15:0] command,
    output bit[15:0] data[$],output int status);
  bit [19:0] sym;
  bit [11:0] trailer;
  bit [4:0] crc;
  status=1; data.delete(); crc=31;
  if(edges.size()<52 || (edges.size()-12)%20) return;
  for(int i=0;i<edges.size()-12;i+=20) begin
    for(int j=0;j<20;j++) sym[19-j]=edges[i+j];
    if(sym[1:0]!=hdr_parity(sym[17:2])) begin status=2; return; end
    if(i==0) begin
      if(sym[19:18]!=1 || !sym[0]) return;
      command=sym[17:2];
    end else begin
      if(!sym[19]) return;
      data.push_back(sym[17:2]);
    end
    crc=hdr_crc(crc,sym[17:2]);
  end
  for(int i=0;i<12;i++) trailer[11-i]=edges[edges.size()-12+i];
  status=trailer=={2'b01,4'hc,crc,1'b1}?0:3;
endtask
// Keep generating SCL after losing arbitration. The sampled prefix belongs
// to the winner and cannot be discarded or clocked a second time.
task automatic resolve_header(input byte unsigned proposed,
    output logic [7:0] observed,output bit won,output int unsigned loss_bit);
  sda_oe=0; sda_out=0; scl=1; tick();
  won=sda_in===1; loss_bit=won?9:8;
  sda_oe=won; tick(); scl=0;
  for(int i=7;i>=0;i--) begin
    sda_oe=won && !proposed[i]; tick(); scl=1; tick();
    observed[i]=sda_in;
    if(won && observed[i]!==proposed[i]) begin
      won=0; loss_bit=i;
    end
    scl=0;
  end
  sda_oe=0;
endtask

task automatic arbitrate_sdr(input byte unsigned header,output bit won);
  logic [7:0] actual;
  int unsigned loss;
  resolve_header(header,actual,won,loss);
  // The header-only API has no event policy. NACK the winning request
  // before releasing the bus so retry_header never leaves an event hanging.
  if(!won) begin
    tick(); scl=1; tick(); scl=0; stop_bus();
  end
endtask

task automatic event_frame(input bit [127:0] allowed,with_data,
    input bit allow_join,input int unsigned max_bytes,
    output logic [7:0] header,output logic [7:0] payload[$],output int unsigned status,
    input bit [127:0] allowed_role='0,input mode0_ibi_capture timing_capture=null);
  scl=1; sda_oe=0; wait(sda_in===0);
  sda_out=0; sda_oe=1; tick(); scl=0; sda_oe=0;
  for(int j=7;j>=0;j--) begin tick(); scl=1; tick(); header[j]=sda_in; scl=0; end
  event_tail(allowed,with_data,allow_join,max_bytes,header,payload,status,allowed_role,timing_capture);
endtask

task automatic event_tail(input bit [127:0] allowed,with_data,
    input bit allow_join,input int unsigned max_bytes,input logic [7:0] header,
    output logic [7:0] payload[$],output int unsigned status,input bit [127:0] allowed_role='0,
    input mode0_ibi_capture timing_capture=null);
  logic [7:0] value;
  bit accept,read_data;
  payload.delete(); status=0;
  if($isunknown(header)) status=5;
  else if(header==8'h04) accept=allow_join;
  else if(header[0] && legal_da(header[7:1])) begin
    read_data=with_data[header[7:1]];
    accept=allowed[header[7:1]] && (!read_data || max_bytes!=0);
  end else if(!header[0] && legal_da(header[7:1])) accept=allowed_role[header[7:1]];
  if(!accept && !status) status=2;
  sda_oe=accept; sda_out=0; tick(); scl=1;
  if(timing_capture!=null && accept && read_data) timing_capture.ack_ns=$realtime;
  tick();
  if(!$isunknown(header) && sdr_ce1_mismatch(!accept)) begin
    status=SDR_CE1_STATUS;
    scl=0;
    stop_bus();
    return;
  end
  scl=0; sda_oe=0;
  if(accept && read_data) repeat(max_bytes) begin
    for(int j=7;j>=0;j--) begin tick(); scl=1; tick(); value[j]=sda_in; scl=0; end
    payload.push_back(value);
    if($isunknown(value)) status=5;
    tick();
    if(timing_capture!=null && payload.size()==1 && value[7:5]===3'b100 && timing_capture.mdb_stall)
      #(timing_capture.mdb_stall);
    scl=1;
    if(timing_capture!=null && payload.size()==1) timing_capture.mdb_t_ns=$realtime;
    tick();
    if(sda_in!==1) begin
      if(sda_in!==0) status=5;
      scl=0; break;
    end
    if(payload.size()==max_bytes || status) begin
      // Take over an open T bit before the falling edge, then issue STOP.
      sda_out=0; sda_oe=1; tick();
      if(!status) status=4;
      if(sdr_ce1_mismatch(0)) status=SDR_CE1_STATUS;
      scl=0;
      break;
    end
    scl=0;
  end
  if(status==SDR_CE1_STATUS) payload.delete();
  stop_bus();
endtask

task automatic rstact_bytes(input bit directed,input byte unsigned action,
    output bit mismatch);
  byte unsigned command;
  command=directed?8'h9a:8'h2a;
  sdr_checked_byte(command,1,1,mismatch);
  if(!mismatch) sdr_checked_byte(action,1,1,mismatch);
endtask

task automatic drive_target_reset(input time hold_time,input bit from_idle,
                                  output int unsigned status);
  logic [7:0] header;
  logic [7:0] ignored[$];
  int unsigned ignored_status;
  bit competing;
  status=0;
  if(from_idle) begin
    sda_oe=0;
    tick();
    competing=sda_in===1'b0;
    scl=0;
    #(hold_time);
    if(competing || sda_in!==1'b1) begin
      for(int j=7;j>=0;j--) begin tick(); scl=1; tick(); header[j]=sda_in; scl=0; end
      event_tail('0,'0,0,0,header,ignored,ignored_status);
      status=$isunknown(header)?5:7;
      return;
    end
  end else #(hold_time);
  sda_out=1; sda_oe=1;
  #(hold_time);
  repeat(14) begin
    sda_out=!sda_out;
    #(hold_time);
    if(sda_in!==sda_out) begin status=5; stop_bus(); return; end
  end
  scl=1; #(hold_time);
  sda_out=0; #(hold_time);
  sda_oe=0; #(hold_time);
endtask

task automatic target_reset(input bit use_broadcast,input byte unsigned broadcast_action,
    input bit [6:0] targets[$],input byte unsigned actions[$],input time hold_time,
    output int unsigned status);
  logic [7:0] observed;
  logic ack_level;
  logic [7:0] ignored[$];
  int unsigned loss,ignored_status;
  bit won,done;
  status=1;
  if($isunknown(hold_time) || hold_time<32ns || targets.size()!=actions.size() ||
     (use_broadcast && !(broadcast_action inside {0,1,2}))) return;
  foreach(targets[i]) begin
    if(!legal_da(targets[i]) || !(actions[i] inside {0,1,2})) return;
    for(int j=0;j<i;j++) if(targets[j]==targets[i]) return;
  end
  if(rst_n!==1) begin status=6; return; end
  if(scl!==1 || sda_oe!==0) begin status=3; return; end
  fork begin
    fork
      begin
        if(!use_broadcast && !targets.size()) drive_target_reset(hold_time,1,status);
        else for(int attempt=0;attempt<2;attempt++) begin
          resolve_header(8'hfc,observed,won,loss);
          if(!won) begin
            event_tail('0,'0,0,0,observed,ignored,ignored_status);
            status=$isunknown(observed)?5:7;
          end else begin
            bit broadcast_phase,mismatch;
            broadcast_phase=1;
            sample_sdr_header_ack(ack_level);
            if(ack_level===0 && use_broadcast) rstact_bytes(0,broadcast_action,mismatch);
            foreach(targets[i]) begin
              if(ack_level!==0 || mismatch) break;
              if(use_broadcast || i) begin
                broadcast_phase=1;
                checked_sdr_header(8'hfc,ack_level,mismatch);
              end
              if(ack_level!==0 || mismatch) break;
              rstact_bytes(1,actions[i],mismatch);
              if(mismatch) break;
              broadcast_phase=0;
              checked_sdr_header({targets[i],1'b0},ack_level,mismatch);
            end
            if(mismatch) begin
              status=SDR_CE1_STATUS;
              stop_bus();
              if(rst_n===1 && observed_scl===1 && sda_in===1) continue;
              break;
            end
            if(ack_level===0) drive_target_reset(hold_time,0,status);
            else begin
              status=ack_level===1?2:5;
              if(broadcast_phase) finish_broadcast_nack(ack_level);
              else stop_bus();
            end
          end
          break;
        end
        if(!status) begin
          capabilities.delete(); active_endxfer.delete(); group_members.delete();
        end
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); status=6; end
endtask

task automatic receive_event(input bit [127:0] allowed,with_data,input bit allow_join,
    input int unsigned max_bytes,budget,output logic [7:0] header,
    output logic [7:0] payload[$],output int unsigned status,input bit [127:0] allowed_role='0,
    input mode0_ibi_capture timing_capture=null);
  bit done;
  status=1; header='x; payload.delete();
  if(timing_capture!=null) begin
    timing_capture.ack_ns=0.0;
    timing_capture.mdb_t_ns=0.0;
  end
  if(!budget) return;
  fork begin
    fork
      begin
        for(int attempt=0;attempt<2;attempt++) begin
          if(attempt && timing_capture!=null) begin
            timing_capture.ack_ns=0.0;
            timing_capture.mdb_t_ns=0.0;
          end
          event_frame(allowed,with_data,allow_join,max_bytes,header,payload,status,allowed_role,timing_capture);
          if(status!=SDR_CE1_STATUS) break;
        end
        done=1;
      end
      repeat(budget) sample_edge();
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done) begin idle(); status=rst_n===1?3:6; end
endtask

task automatic receive_pending_read(input bit [127:0] allowed,
    input int unsigned max_ibi_bytes,budget,output pending_read_notice_t notice,
    output int unsigned status,input pending_read_tracker tracker=null);
  logic [7:0] header,payload[$];
  notice.source='x;
  notice.mdb='x;
  notice.context_bytes.delete();
  notice.context_truncated=0;
  status=1;
  if(rst_n!==1 || !max_ibi_bytes || !budget || !allowed) return;
  receive_event(allowed,allowed,0,max_ibi_bytes,budget,header,payload,status);
  if(!(status inside {0,4,5}) || !payload.size() || $isunknown(header)) return;
  if(status==5 && !is_pending_read_mdb(payload[0])) return;
  notice.source=header[7:1];
  notice.mdb=payload[0];
  notice.context_truncated=status!=0;
  for(int i=1;i<payload.size();i++) notice.context_bytes.push_back(payload[i]);
  if(status!=5) status=is_pending_read_mdb(notice.mdb)?0:8;
  if(tracker!=null && is_pending_read_mdb(notice.mdb) && !tracker.record_notice(notice))
    status=9;
endtask

// A valid STOP commits the protocol offer. A repeated broadcast header cancels it.
task automatic offer_controller_role(input bit [6:0] candidate,input bit commit_offer,
    input int unsigned budget,output logic [7:0] response,output int unsigned status,
    input bit managed_stop=0);
  bit done;
  status=1; response='x;
  if(!legal_da(candidate) || group_members.exists(candidate) || !budget) return;
  if(shared_handoff && (!controller_role_active ||
     (commit_offer && (!managed_stop || (pass_back_armed && !borrowed_role_done))))) return;
  if(rst_n!==1) begin status=6; return; end
  if(observed_scl!==1 || sda_in!==1) begin status=3; return; end
  fork begin
    fork
      begin
        const octet_t opcode=8'h91;
        for(int attempt=0;attempt<2;attempt++) begin
          logic [7:0] header,ignored[$];
          logic ack;
          bit won,malformed_response,mismatch,cancel_failed;
          int unsigned loss,event_status;
          response='x;
          resolve_header(8'hfc,header,won,loss);
          if(!won) begin
            event_tail('0,'0,0,0,header,ignored,event_status);
            status=event_status==5?5:7;
          end else begin
            bit broadcast_failed;
            sample_sdr_header_ack(ack);
            broadcast_failed=ack!==0;
            if(ack===0) begin
              sdr_checked_byte(opcode,1,1,mismatch);
              if(!mismatch) checked_sdr_header({candidate,1'b1},ack,mismatch);
              if(mismatch) status=SDR_CE1_STATUS;
              else if(ack===0) begin
                logic [7:0] bytes_q[$];
                int unsigned read_status;
                read_sdr_ccc_response(1,1,bytes_q,read_status,null,0);
                if(!read_status) response=bytes_q[0];
                mismatch=read_status==SDR_CE1_STATUS;
                malformed_response=read_status!=0 || response!=={candidate,~^candidate};
                status=malformed_response?5:0;
              end else status=ack===1?2:5;
              if(status || !commit_offer) begin
                checked_sdr_header(8'hfc,ack,cancel_failed);
                broadcast_failed=!cancel_failed && ack!==0;
                mismatch|=cancel_failed;
                if(!status) status=9;
              end
            end else status=ack===1?2:5;
            if(broadcast_failed) finish_broadcast_nack(ack);
            else stop_bus(!managed_stop || status!=0);
            if(mismatch) status=SDR_CE1_STATUS;
          end
          if(cancel_failed || (!malformed_response && !mismatch) ||
             rst_n!==1 || observed_scl!==1 || sda_in!==1) break;
        end
        done=1;
      end
      repeat(budget) sample_edge();
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); response='x; status=rst_n===1?3:6; end
endtask

task automatic accept_event(input bit accept,input int unsigned max_bytes,
   output bit[7:0] header,output logic[7:0] payload[$]);
  logic [7:0] sampled;
  int unsigned ignored;
  repeat(2) begin
    event_frame({128{accept}},{128{max_bytes!=0}},accept,max_bytes,sampled,payload,ignored);
    if(ignored!=SDR_CE1_STATUS) break;
  end
  header=sampled;
endtask


task automatic retry_header(input byte unsigned h,input int unsigned attempts,output bit ack);
  bit won;
  logic ack_level;
  ack=0;
  for(int i=0;i<attempts;i++) begin
    arbitrate_sdr(h,won);
    if(won) begin
      sample_sdr_header_ack(ack_level);
      ack=ack_level===0;
      if(ack) return;
      if(h==8'hfc) finish_broadcast_nack(ack_level);
      else stop_bus();
    end
    repeat(2+(1<<(i>6?6:i))) tick();
  end
endtask
task automatic group_capability(input bit [6:0] address,
                                output bit [1:0] capacity_code,output int unsigned status);
  logic [7:0] capability[$];
  capacity_code=0;
  status=1;
  if(group_members.exists(address)) return;
  ccc_read_bytes(8'h95,address,2,4,capability,status);
  if(!status) capacity_code=capability[1][5:4];
endtask

task automatic assign_group_address(input bit [6:0] group_addr,input bit [6:0] targets[$],
    input bit [127:0] occupied,output int unsigned completed,status);
  logic ack_level;
  bit ack,done;
  completed=0; status=1;
  if(!legal_da(group_addr) || !targets.size() ||
     (occupied[group_addr] && !group_members.exists(group_addr))) return;
  foreach(targets[i]) begin
    if(!legal_da(targets[i]) || targets[i]==group_addr || group_members.exists(targets[i])) return;
    for(int j=0;j<i;j++) if(targets[i]==targets[j]) return;
  end
  if(rst_n!==1) begin status=6; return; end
  if(scl!==1 || sda_in!==1) begin status=3; return; end
  fork begin
    fork
      begin
        repeat(2) begin
          bit mismatch;
          retry_header(8'hfc,4,ack);
          status=ack?0:2;
          if(ack) begin
            const byte unsigned opcode=8'h9b;
            bit [7:0] encoded;
            sdr_checked_byte(opcode,1,1,mismatch);
            encoded={group_addr,1'b0};
            foreach(targets[i]) begin
              if(mismatch) break;
              if(i<completed) continue;
              if(!group_members.exists(group_addr) || !group_members[group_addr][targets[i]]) begin
                checked_sdr_header({targets[i],1'b0},ack_level,mismatch);
                if(mismatch) break;
                if(ack_level!==0) begin status=ack_level===1?2:5; break; end
                sdr_checked_byte(encoded,1,1,mismatch);
                if(mismatch) break;
                group_members[group_addr][targets[i]]=1;
              end
              completed++;
            end
            stop_bus();
          end
          if(!mismatch) break;
          status=SDR_CE1_STATUS;
          if(rst_n!==1 || observed_scl!==1 || sda_in!==1) break;
        end
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); completed=0; status=6; end
endtask

// Validate the entire announcement before driving any frame on the bus.
task automatic announce_topology(input device_list_t devices,input group_list_t groups,
    output int unsigned completed,status,input bit group_updates_only=0);
  topology_frames_t frames;
  bit ack,done;
  completed=0; status=1;
  if(!build_topology_frames(devices,groups,group_updates_only,frames)) return;
  if(rst_n!==1) begin status=6; return; end
  if(scl!==1 || sda_in!==1) begin status=3; return; end
  fork begin
    fork
      begin
        status=0;
        foreach(frames[i]) begin
          repeat(2) begin
            bit mismatch;
            retry_header(8'hfc,4,ack);
            if(!ack) begin status=2; break; end
            sdr_checked_byte(frames[i].opcode,1,1,mismatch);
            foreach(frames[i].data[k]) begin
              if(mismatch) break;
              sdr_checked_byte(frames[i].data[k],1,1,mismatch);
            end
            stop_bus();
            status=mismatch?SDR_CE1_STATUS:0;
            if(!mismatch || rst_n!==1 || observed_scl!==1 || sda_in!==1) break;
          end
          if(status) break;
          completed++;
        end
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); status=6; completed=0; end
endtask

task automatic reset_group_addresses(input bit broadcast,input bit [6:0] address,
                                     output int unsigned status);
  bit ack;
  status=1;
  if(!broadcast && !legal_da(address)) return;
  if(rst_n!==1) begin status=6; return; end
  if(scl!==1 || sda_in!==1) begin status=3; return; end
  ccc_write(broadcast?8'h2c:8'h9c,address,{},ack);
  status=ack?0:2;
endtask

task automatic discover_hdr(input bit[6:0] address,output bit supported);
  bit ack;
  const bit [7:0] cmd=8'he0;
  supported=0;
  repeat(2) begin
    logic [7:0] bytes_q[$];
    int unsigned status;
    bit mismatch;
    logic target_ack;
    if(rst_n!==1) return;
    retry_header(8'hfc,4,ack);
    if(!ack) return;
    sdr_checked_byte(cmd,1,1,mismatch);
    if(!mismatch) checked_sdr_header({address,1'b1},target_ack,mismatch);
    if(mismatch) begin stop_bus(); continue; end
    if(target_ack!==0) begin stop_bus(); return; end
    read_sdr_ccc_response(1,1,bytes_q,status,null,1);
    stop_bus();
    if(!status) begin
      capabilities[address]=bytes_q[0];
      supported=bytes_q[0][0];
      return;
    end
  end
endtask
task automatic hdr_exit(input time hold_time=0);
  scl=0;
  if(hold_time) #(hold_time);
  sda_out=1;
  sda_oe=1;
  repeat(4) begin
    sda_out=1;
    if(hold_time) #(hold_time); else tick();
    sda_out=0;
    if(hold_time) #(hold_time); else tick();
  end
  if(hold_time) begin
    scl=1;
    #(hold_time);
    sda_oe=0;
    #(hold_time);
  end else stop_bus();
endtask
task automatic group_hdr_supported(input bit [6:0] address,output bit supported);
  logic [7:0] capability[$];
  int unsigned rc;
  supported=0;
  if(!group_members.exists(address) || !group_members[address]) return;
  for(int i=0;i<128;i++) if(group_members[address][i]) begin
    ccc_read_bytes(8'h95,i[6:0],2,4,capability,rc);
    if(rc || !capability[0][0]) return;
  end
  supported=1;
endtask

// Fixed-length DDR using default write preamble and target-driven read data.
task automatic managed_ddr(input byte unsigned opcode,input bit[6:0] address,
    inout bit[15:0] data[$],output int status);
  bit ack,capable;
  bit[1:0] preambles[$];
  bit edges[$];
  logic observed[$];
  bit[15:0] command,decoded[$];
  status=4;
  if(!data.size()) return;
  if(group_members.exists(address)) begin
    if(opcode[7]) return;
    group_hdr_supported(address,capable);
    if(!capable) return;
  end else if(!capabilities.exists(address)) begin
    discover_hdr(address,capable); if(!capable) return;
  end
  if(!group_members.exists(address) && !capabilities[address][0]) return;
  enter_hdr_ddr(ack);
  if(!ack) return;
  foreach(data[i]) preambles.push_back(i==0?2:3);
  hdr_encode(opcode,address,data,preambles,edges);
  if(!opcode[7]) begin hdr_ddr_edges(edges,0,observed); status=0; end
  else begin
    edges=edges[0:19];
    hdr_ddr_edges(edges,data.size()*20+12,observed);
    foreach(observed[i]) begin
      if($isunknown(observed[i])) begin hdr_exit(); status=5; return; end
      edges.push_back(observed[i]);
    end
    hdr_decode(edges,command,decoded,status);
    if(!status) data=decoded;
  end
  hdr_exit();
endtask


// One clock transition. Release SDA on peer-owned edges, including open-drain decisions.
int unsigned ddr_setup_ticks=1,ddr_hold_ticks=1;
task automatic flow_edge(input bit drive,value,output logic sampled);
  sda_oe=drive; sda_out=value;
  repeat(ddr_setup_ticks) tick();
  scl=!scl; sampled=sda_in;
  repeat(ddr_hold_ticks) tick();
endtask
// Exchange one HDR-DDR command and its data while already in HDR mode.
task automatic flow_ddr_words(input byte unsigned opcode,input bit[6:0] address,
    input bit write_ack,early,crc_after_stop,input int unsigned max_read,
    inout bit[15:0] data[$],output int unsigned transferred,status,
    input bit park_first=0);
  bit rd,abort_now;
  bit [15:0] w;
  bit [19:0] symbol;
  bit [4:0] crc;
  logic sample,first,second;
  logic [17:0] raw;
  logic [9:0] trailer;
  rd=opcode[7]; transferred=0; status=4;
  if((rd && !max_read) || (!rd && !data.size()) || !ddr_setup_ticks || !ddr_hold_ticks) return;
  w={opcode,address,1'b0}; w[0]=^(w&16'h5554);
  symbol={2'b01,w,hdr_parity(w)}; crc=hdr_crc(31,w);
  for(int i=19;i>=0;i--) flow_edge(1,symbol[i],sample);
  status=0;
  if(rd) data.delete();
  forever begin
    if(!rd && transferred==data.size()) begin
      flow_edge(1,0,sample); flow_edge(1,1,sample); break;
    end
    flow_edge((!rd || !transferred) && !(park_first && !transferred),1,first);
    if(first===0 && rd && transferred) begin
      flow_edge(0,0,second); if(second!==1) status=1;
      break;
    end
    if(first!==1) begin status=5; break; end
    if(!transferred) begin
      flow_edge(!rd && !write_ack,0,second);
      if(second!==0) begin status=second===1?6:5; break; end
    end else if(rd) begin
      abort_now=transferred>=max_read;
      flow_edge(abort_now,0,second);
      if(abort_now) begin status=7; break; end
      if(second!==1) begin status=5; break; end
    end else begin
      flow_edge(!early,1,second);
      if(second===0) begin status=7; break; end
      if(second!==1) begin status=5; break; end
    end
    if(rd) begin
      for(int j=17;j>=0;j--) flow_edge(0,0,raw[j]);
      w=raw[17:2];
      if($isunknown(raw) || raw[1:0]!==hdr_parity(w)) begin status=2; break; end
      data.push_back(w);
    end else begin
      w=data[transferred]; raw={w,hdr_parity(w)};
      for(int j=17;j>=0;j--) flow_edge(1,raw[j],sample);
    end
    crc=hdr_crc(crc,w); transferred++;
  end
  if(status==0 || (status==7 && crc_after_stop)) begin
    trailer={4'hc,crc,1'b1};
    for(int j=9;j>=0;j--) begin
      bit drive;
      drive=!rd || (status==7 && j>=6);
      flow_edge(drive,trailer[j],sample);
      if(!drive && sample!==trailer[j]) status=3;
    end
  end
endtask

task automatic enter_hdr_ddr(output bit ack);
  start_arbitrated_sdr_ccc(8'h20,ack);
endtask

task automatic start_arbitrated_sdr_ccc(input octet_t command,output bit ack);
  repeat(2) begin
    bit mismatch;
    retry_header(8'hfc,4,ack);
    if(!ack) return;
    sdr_checked_byte(command,1,1,mismatch);
    if(!mismatch) return;
    stop_bus();
    ack=0;
    if(rst_n!==1 || observed_scl!==1 || sda_in!==1) return;
  end
endtask

// Match flags to ENDXFER settings already negotiated with this target.
task automatic flow_ddr(input byte unsigned opcode,input bit[6:0] address,
    input bit write_ack,early,crc_after_stop,input int unsigned max_read,
    inout bit[15:0] data[$],output int unsigned transferred,status);
  bit ack,rd,supported;
  rd=opcode[7]; transferred=0; status=4;
  if((rd && !max_read) || (!rd && !data.size()) || !ddr_setup_ticks || !ddr_hold_ticks) return;
  if(group_members.exists(address)) begin
    if(rd) return;
    group_hdr_supported(address,supported);
    if(!supported) return;
  end else begin
    if(!capabilities.exists(address)) begin
      discover_hdr(address,supported); if(!supported) return;
    end
    if(!capabilities[address][0]) return;
  end
  enter_hdr_ddr(ack);
  if(!ack) return;
  flow_ddr_words(opcode,address,write_ack,early,crc_after_stop,max_read,data,transferred,status);
  hdr_exit();
endtask


task automatic fetch_pending_read_hdr_ddr(input pending_read_notice_t notice,
    input logic [7:0] opcode,input int unsigned expected_bytes,
    output logic [7:0] payload[$],output int unsigned status);
  bit [15:0] words[$];
  int unsigned word_count,transferred;
  payload.delete();
  status=4;
  if($isunknown({notice.source,opcode,expected_bytes}) || !is_pending_read_mdb(notice.mdb) ||
     !legal_da(notice.source) || !opcode[7] || !expected_bytes || expected_bytes>32'h7ffffffe) return;
  word_count=(expected_bytes+1)/2;
  flow_ddr(opcode,notice.source,0,0,0,word_count,words,transferred,status);
  if(status) return;
  if(words.size()!=word_count || (expected_bytes%2 && words[word_count-1][7:0]!=0)) begin
    status=1;
    return;
  end
  foreach(words[i]) begin
    payload.push_back(words[i][15:8]);
    if(payload.size()<expected_bytes) payload.push_back(words[i][7:0]);
  end
endtask

// Defining byte belongs before the repeated START of a directed CCC.
task automatic endxfer(input bit broadcast,rd,input bit[6:0] address,
    input byte unsigned subcommand,inout byte unsigned value,output bit ok);
  byte unsigned cmd;
  ok=0;
  if(!(subcommand inside {ENDXFER_SETUP,ENDXFER_APPLY}) ||
     (!broadcast && !legal_da(address)) ||
     (rd && (broadcast || group_members.exists(address)))) return;
  if(!rd) begin
    if(broadcast) active_endxfer.delete();
    else if(group_members.exists(address)) begin
      for(int i=0;i<128;i++) if(group_members[address][i]) active_endxfer.delete(i[6:0]);
    end else active_endxfer.delete(address);
  end
  cmd=broadcast?ENDXFER_BCAST:ENDXFER_DIRECT;
  repeat(2) begin
    bit mismatch;
    logic target_ack;
    retry_header(8'hfc,4,ok);
    if(!ok) return;
    sdr_checked_byte(cmd,1,1,mismatch);
    if(!mismatch) sdr_checked_byte(subcommand,1,1,mismatch);
    if(!mismatch && !broadcast) begin
      checked_sdr_header({address,rd},target_ack,mismatch);
      ok=target_ack===0;
    end
    if(!mismatch && ok && rd) begin
      logic [7:0] bytes_q[$];
      int unsigned read_status;
      read_sdr_ccc_response(1,1,bytes_q,read_status,null,0);
      mismatch=read_status==SDR_CE1_STATUS;
      ok=!read_status;
      if(ok) value=bytes_q[0];
    end else if(!mismatch && ok) sdr_checked_byte(value,1,1,mismatch);
    stop_bus();
    if(!mismatch) return;
    ok=0;
    if(rst_n!==1 || observed_scl!==1 || sda_in!==1) return;
  end
endtask

task automatic set_endxfer(input bit broadcast,input bit[6:0] address,
    input byte unsigned setting,output bit ok);
  byte unsigned v;
  bit [127:0] targets;
  ok=0; targets='0;
  if(!legal_da(address) || !valid_ddr_endxfer(setting)) return;
  if(group_members.exists(address)) targets=group_members[address];
  else targets[address]=1;
  if(!targets) return;
  v=setting;
  endxfer(broadcast,0,address,ENDXFER_SETUP,v,ok);
  if(!ok) return;
  for(int i=0;i<128;i++) if(targets[i]) begin
    endxfer(0,1,i[6:0],ENDXFER_SETUP,v,ok);
    if(!ok || v!=setting) begin ok=0; return; end
  end
  v=ENDXFER_APPLY;
  endxfer(broadcast,0,address,ENDXFER_APPLY,v,ok);
  if(!ok) return;
  for(int i=0;i<128;i++) if(targets[i]) begin
    endxfer(0,1,i[6:0],ENDXFER_APPLY,v,ok);
    if(!ok || v!=setting) begin ok=0; return; end
  end
  for(int i=0;i<128;i++) if(targets[i]) active_endxfer[i[6:0]]=setting;
endtask
task automatic configured_ddr(input byte unsigned opcode,input bit[6:0] address,
    input byte unsigned setting,input bit write_ack,early,input int unsigned max_read,
    inout bit[15:0] words[$],output int unsigned count,status);
  bit ok,configured;
  if(!valid_ddr_endxfer(setting) || (!opcode[7] &&
     (write_ack!=!setting[4] || early!=!setting[5])) ||
     (opcode[7] && group_members.exists(address))) begin count=0; status=8; return; end
  if(group_members.exists(address)) begin
    configured=1;
    for(int i=0;i<128;i++) if(group_members[address][i] &&
       (!active_endxfer.exists(i[6:0]) || active_endxfer[i[6:0]]!=setting)) configured=0;
  end else configured=active_endxfer.exists(address) && active_endxfer[address]==setting;
  if(!configured) begin
    set_endxfer(0,address,setting,ok);
    if(!ok) begin count=0; status=8; return; end
  end
  flow_ddr(opcode,address,write_ack,early,setting[7:6]==1,max_read,words,count,status);
endtask


// A broadcast arbitration header protects both private SDR directions.
// No private payload is issued until the controller has won the bus.
task automatic sdr_window(input bit use_pointer,input longint unsigned offset,
    input int unsigned pointer_bytes,input bit lsb_first,output int unsigned pointer_sent,
    input bit [6:0] dest,input bit rd,
    input logic [7:0] outgoing[$],input int unsigned read_count,
    input bit [127:0] allowed,with_data,input bit allow_join,
    input int unsigned max_bytes,attempts,budget,
    output logic [7:0] incoming[$],event_headers[$],event_bytes[$],
    output int unsigned event_lengths[$],event_codes[$],loss_bits[$],
    output int unsigned transferred,status,elapsed,input bit classify_target_nack=0,
    input bit report_read_limit=0);
  bit done;
  elapsed=0; pointer_sent=0;
  incoming.delete(); event_headers.delete(); event_bytes.delete();
  event_lengths.delete(); event_codes.delete(); loss_bits.delete();
  transferred=0; status=1;
  if(!attempts || !budget || !legal_da(dest) || (rd && group_members.exists(dest)) ||
     (rd && (!read_count || outgoing.size())) ||
     (!rd && (read_count || !outgoing.size()))) return;
  if(use_pointer) begin
    if(!pointer_bytes || pointer_bytes>4 || offset>=(64'd1<<(8*pointer_bytes))) return;
    if((rd?read_count:outgoing.size())>(64'd1<<(8*pointer_bytes))-offset) return;
  end
  foreach(outgoing[i]) if($isunknown(outgoing[i])) return;
  status=7;
  fork begin
    fork
      begin
        repeat(attempts) begin
          logic [7:0] header,bytes_q[$];
          logic ack_level;
          bit won,mismatch;
          int unsigned loss,code;
          pointer_sent=0;
          transferred=0;
          resolve_header(8'hfc,header,won,loss);
          if(!won) begin
            event_tail(allowed,with_data,allow_join,max_bytes,header,bytes_q,code);
            event_headers.push_back(header); event_lengths.push_back(bytes_q.size());
            event_codes.push_back(code); loss_bits.push_back(loss);
            foreach(bytes_q[j]) event_bytes.push_back(bytes_q[j]);
            if(code==5) begin status=5; break; end
            continue;
          end
          sample_sdr_header_ack(ack_level);
          if(ack_level!==0) begin finish_broadcast_nack(ack_level); status=2; break; end
          checked_sdr_header({dest,rd && !use_pointer},ack_level,mismatch);
          if(mismatch) begin stop_bus(); status=SDR_CE1_STATUS; continue; end
          if(ack_level!==0) begin
            stop_bus(); status=(classify_target_nack && ack_level===1)?8:2; break;
          end
          if(use_pointer) begin
            for(int j=0;j<pointer_bytes;j++) begin
              bit [7:0] octet;
              octet=offset>>(8*(lsb_first?j:pointer_bytes-1-j));
              sdr_checked_byte(octet,1,1,mismatch);
              if(mismatch) break;
              pointer_sent++;
            end
            if(mismatch) begin stop_bus(); status=SDR_CE1_STATUS; continue; end
            if(rd) begin
              checked_sdr_header({dest,1'b1},ack_level,mismatch);
              if(mismatch) begin stop_bus(); status=SDR_CE1_STATUS; continue; end
              if(ack_level!==0) begin
                stop_bus(); status=(classify_target_nack && ack_level===1)?8:2; break;
              end
            end
          end
          status=0;
          if(rd) begin
            repeat(read_count) begin
              logic [7:0] value;
              logic more_data;
              for(int k=7;k>=0;k--) begin
                tick(); scl=1; tick(); value[k]=sda_in; scl=0;
              end
              tick(); scl=1; tick(); more_data=sda_in;
              incoming.push_back(value); transferred++;
              if($isunknown({value,more_data})) status=5;
              else if(report_read_limit && transferred==read_count && more_data===1) status=4;
              if(more_data!==1 || transferred==read_count || status) begin
                sda_out=0; sda_oe=1; tick();
                mismatch=sdr_ce1_mismatch(0);
                scl=0;
                break;
              end
              scl=0;
            end
          end else begin
            foreach(outgoing[j]) begin
              sdr_checked_byte(outgoing[j],1,1,mismatch);
              if(mismatch) break;
              transferred++;
            end
          end
          stop_bus();
          if(mismatch) begin
            incoming.delete();
            status=SDR_CE1_STATUS;
            continue;
          end
          break;
        end
        done=1;
      end
      repeat(budget) begin sample_edge(); elapsed++; end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done) begin idle(); status=rst_n===1?3:6; end
endtask

task automatic fetch_pending_read_sdr(input pending_read_notice_t notice,
    input int unsigned max_read_bytes,attempts,budget,
    output logic [7:0] data[$],output int unsigned status);
  logic [7:0] event_headers[$],event_bytes[$];
  int unsigned event_lengths[$],event_codes[$],loss_bits[$],pointer_sent,transferred,elapsed;
  data.delete(); status=1;
  if(rst_n!==1 || $isunknown(notice.source) || !is_pending_read_mdb(notice.mdb)) return;
  sdr_window(0,0,0,0,pointer_sent,notice.source,1,{},max_read_bytes,
             '0,'0,0,0,attempts,budget,data,event_headers,event_bytes,event_lengths,
             event_codes,loss_bits,transferred,status,elapsed,0,1);
endtask

task automatic arbitrated_sdr(input bit [6:0] dest,input bit rd,
    input logic [7:0] outgoing[$],input int unsigned read_count,
    input bit [127:0] allowed,with_data,input bit allow_join,
    input int unsigned max_bytes,attempts,budget,
    output logic [7:0] incoming[$],event_headers[$],event_bytes[$],
    output int unsigned event_lengths[$],event_codes[$],loss_bits[$],
    output int unsigned transferred,status);
  int unsigned unused,elapsed;
  sdr_window(0,0,0,0,unused,dest,rd,outgoing,read_count,allowed,with_data,
             allow_join,max_bytes,attempts,budget,incoming,event_headers,event_bytes,
             event_lengths,event_codes,loss_bits,transferred,status,elapsed);
endtask

task automatic register_sdr(input bit [6:0] dest,input bit rd,input longint unsigned offset,
    input int unsigned pointer_bytes,input bit lsb_first,
    input logic [7:0] outgoing[$],input int unsigned read_count,
    input bit [127:0] allowed,with_data,input bit allow_join,
    input int unsigned max_bytes,attempts,budget,
    output logic [7:0] incoming[$],event_headers[$],event_bytes[$],
    output int unsigned event_lengths[$],event_codes[$],loss_bits[$],
    output int unsigned pointer_sent,transferred,status);
  int unsigned elapsed;
  sdr_window(1,offset,pointer_bytes,lsb_first,pointer_sent,dest,rd,outgoing,
             read_count,allowed,with_data,allow_join,max_bytes,attempts,budget,
             incoming,event_headers,event_bytes,event_lengths,event_codes,
             loss_bits,transferred,status,elapsed);
endtask


// Wait for Hot-Join or start enumeration immediately. A competing IBI
// is serviced on its winning header before retrying the broadcast.
task automatic join_discover(input bit [127:0] candidates,occupied,allowed,with_data,
    input bit wait_for_join,input int unsigned max_bytes,attempts,budget,
    output bit [6:0] assigned[$],output logic [63:0] identities[$],
    output bit [127:0] reserved,output logic [7:0] event_headers[$],event_bytes[$],
    output int unsigned event_lengths[$],event_codes[$],loss_bits[$],status);
  bit [6:0] pool[$];
  bit done,joined;
  bit [127:0] held;
  logic [63:0] accepted[$];
  status=1; reserved=occupied|group_address_mask(); held=reserved; joined=!wait_for_join;
  assigned.delete(); identities.delete(); event_headers.delete(); event_bytes.delete();
  event_lengths.delete(); event_codes.delete(); loss_bits.delete();
  if(!budget || !attempts) return;
  for(int i=0;i<128;i++)
    if(candidates[i] && !reserved[i] && legal_da(i[6:0])) pool.push_back(i[6:0]);
  if(!pool.size()) begin status=8; return; end
  status=7;
  fork begin
    fork
      begin
        repeat(attempts) begin
          logic [7:0] header,payload[$];
          bit won;
          int unsigned loss,code;
          won=0; loss=8;
          if(!joined) event_frame(allowed,with_data,1,max_bytes,header,payload,code);
          else begin
            resolve_header(8'hfc,header,won,loss);
            if(won) begin
              logic ack_level;
              sample_sdr_header_ack(ack_level);
              if(ack_level!==0) begin
                status=$isunknown(ack_level)?5:2;
                finish_broadcast_nack(ack_level);
              end else begin
                daa_rounds(pool,accepted,held,status);
              end
              break;
            end
            event_tail(allowed,with_data,1,max_bytes,header,payload,code);
          end
          event_headers.push_back(header); event_lengths.push_back(payload.size());
          event_codes.push_back(code); loss_bits.push_back(loss);
          foreach(payload[j]) event_bytes.push_back(payload[j]);
          if(code==5) begin status=5; break; end
          if(!code && header==8'h04) joined=1;
          // A legal IBI source is already assigned, even if its event
          // was refused. Exclude it before the next ENTDAA attempt.
          if(header[0] && legal_da(header[7:1])) begin
            held[header[7:1]]=1;
            for(int k=pool.size()-1;k>=0;k--)
              if(pool[k]==header[7:1]) pool.delete(k);
            if(!pool.size()) begin status=8; break; end
          end
        end
        done=1;
      end
      repeat(budget) sample_edge();
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done) begin idle(); status=rst_n===1?3:6; end
  identities=accepted; reserved=held;
  foreach(accepted[i]) assigned.push_back(pool[i]);
endtask


// Last progress survives cancellation of the calling sequence. Reset
// invalidates the address inventory, just as it does on the target side.
bit [127:0] remap_reserved;
bit [6:0] remap_current[$];
int unsigned remap_completed;
bit remap_uncertain;
always @(negedge rst_n) begin
  remap_reserved=0; remap_current.delete(); remap_completed=0; remap_uncertain=0;
end

// Order moves into vacant slots first. A closed cycle needs one temporary
// address outside the desired set. One spare can serve multiple cycles.
task automatic remap_dynamic(input bit [6:0] original[$],desired[$],
    input logic [63:0] identities[$],input bit [127:0] occupied,spares,
    input bit execute_plan,input int unsigned budget,
    output int unsigned owners[$],output bit [6:0] destinations[$],current[$],
    output bit [127:0] reserved,output int unsigned completed,status);
  bit [127:0] used,goals,initial_slots;
  bit [6:0] simulated[$],temporary;
  bit done;
  int remaining;
  owners.delete(); destinations.delete(); current.delete();
  reserved=occupied|group_address_mask(); completed=0; status=1;
  if(!original.size() || original.size()!=desired.size() ||
     original.size()!=identities.size() || (execute_plan && !budget)) return;
  initial_slots=0; goals=0; remaining=0;
  foreach(original[i]) begin
    if(!legal_da(original[i]) || !legal_da(desired[i]) || initial_slots[original[i]] ||
       group_members.exists(original[i]) || group_members.exists(desired[i]) ||
       goals[desired[i]] || $isunknown(identities[i])) return;
    for(int j=0;j<i;j++) if(identities[j]==identities[i]) return;
    initial_slots[original[i]]=1; goals[desired[i]]=1;
    if(original[i]!=desired[i]) remaining++;
  end
  used=occupied|initial_slots|group_address_mask(); reserved=used;
  current=original; simulated=original;
  if(|(goals & occupied & ~initial_slots)) return;
  temporary=0;
  for(int i=8;i<120;i++) begin
    if(legal_da(i[6:0]) && spares[i] && !used[i] && !goals[i]) begin
      temporary=i[6:0]; break;
    end
  end
  while(remaining) begin
    int pick,waiting;
    bit [6:0] dest;
    pick=-1; waiting=-1;
    foreach(simulated[i]) if(simulated[i]!=desired[i]) begin
      if(waiting<0) waiting=i;
      if(!used[desired[i]]) begin pick=i; break; end
    end
    if(pick<0) begin
      if(!temporary || used[temporary]) begin
        owners.delete(); destinations.delete(); status=8; return;
      end
      pick=waiting; dest=temporary;
    end else begin dest=desired[pick]; remaining--; end
    owners.push_back(pick); destinations.push_back(dest);
    used[simulated[pick]]=0; used[dest]=1; simulated[pick]=dest;
  end
  if(!execute_plan) begin status=0; return; end
  if(rst_n!==1) begin status=6; return; end
  remap_reserved=reserved; remap_current=original;
  remap_completed=0; remap_uncertain=0;
  done=0;
  fork begin
    fork
      begin
        logic [63:0] observed;
        status=0;
        // Validate every current identity before the first mutation.
        foreach(original[i]) begin
          ccc_identity(original[i],observed,status);
          if(status) break;
          if(observed!==identities[i]) begin status=9; break; end
        end
        if(!status) foreach(owners[j]) begin
          bit [6:0] old_addr,new_addr;
          bit [127:0] before_move;
          old_addr=remap_current[owners[j]]; new_addr=destinations[j];
          before_move=remap_reserved;
          remap_reserved[new_addr]=1; remap_uncertain=1;
          set_dynamic(0,old_addr,new_addr,before_move,status);
          if(status) break;
          ccc_identity(new_addr,observed,status);
          if(status) break;
          if(observed!==identities[owners[j]]) begin status=9; break; end
          remap_current[owners[j]]=new_addr; remap_reserved[old_addr]=0;
          remap_completed++; remap_uncertain=0;
        end
        done=1;
      end
      repeat(budget) sample_edge();
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); status=rst_n===1?10:6; end
  if(status==6) begin current.delete(); reserved=occupied; completed=0; return; end
  current=remap_current; reserved=remap_reserved; completed=remap_completed;
endtask

// Collect each identity field across all responding targets before the
// next CCC. A NACK can retire a single slot without discarding other reads.
task automatic identity_group(input bit [6:0] targets[$],input bit skip_nack,
    output logic [63:0] identities[$],output int unsigned codes[$],
    output int unsigned completed,status);
  bit [127:0] used;
  bit [7:0] cmd;
  logic ack_level;
  int unsigned live;
  identities.delete(); codes.delete(); completed=0; status=1; used=0;
  if(!targets.size()) return;
  foreach(targets[i]) begin
    if(!legal_da(targets[i]) || used[targets[i]]) return;
    used[targets[i]]=1;
  end
  if(sda_in!==1 || scl!==1) begin status=3; return; end
  live=targets.size(); status=0;
  repeat(live) begin identities.push_back('x); codes.push_back(6); end
  for(int c=0;c<3 && live;c++) begin
    bit prefix_active;
    cmd=8'h8d+c;
    foreach(targets[i]) begin
      int size,high_bit;
      int unsigned read_status;
      logic [7:0] bytes_q[$];
      bit mismatch;
      if(codes[i]!=6) continue;
      if(!prefix_active) begin
        repeat(2) begin
          start_sdr_ccc(cmd,0,0,ack_level,mismatch);
          if(!mismatch || rst_n!==1 || observed_scl!==1 || sda_in!==1) break;
        end
        if(mismatch) begin status=SDR_CE1_STATUS; return; end
        if(ack_level!==0) begin status=ack_level===1?2:5; return; end
        prefix_active=1;
      end
      checked_sdr_header({targets[i],1'b1},ack_level,mismatch);
      if(!mismatch && ack_level!==0) begin
        status=ack_level===1?2:5;
        codes[i]=status; live--;
        if(skip_nack && status==2) continue;
        stop_bus(); return;
      end
      size=c==0?6:1;
      high_bit=c==0?63:(c==1?15:7);
      if(!mismatch) read_sdr_ccc_response(size,size,bytes_q,read_status,null,0);
      if(mismatch || read_status inside {4,SDR_CE1_STATUS}) begin
        stop_bus();
        prefix_active=0;
        ccc_read_bytes(cmd,targets[i],size,size,bytes_q,read_status,0,0,0,null,0,0,0);
      end
      if(read_status) begin
        status=read_status;
        codes[i]=read_status;
        live--;
        if(skip_nack && read_status==2) continue;
        return;
      end
      foreach(bytes_q[j]) identities[i][high_bit-8*j-:8]=bytes_q[j];
      if(c==2) begin
        codes[i]=0; completed++;
      end
    end
    if(prefix_active) stop_bus();
  end
endtask


// SETAASA acts on the whole bus. The supplied inventory must cover every
// eligible target. Reserve every candidate before inspecting its identity.
task automatic assign_static_addresses(input bit [6:0] targets[$],
    input logic [47:0] expected_pids[$],input bit [127:0] occupied,
    output bit [127:0] reserved,confirmed,output logic [63:0] identities[$],
    output int unsigned codes[$],output int unsigned status);
  bit [127:0] candidates;
  bit seen_pids[bit [47:0]];
  bit ack,mismatch;
  int unsigned completed;
  status=1; reserved=occupied; confirmed='0; candidates='0;
  identities.delete(); codes.delete();
  if(!targets.size() || expected_pids.size()!=targets.size()) return;
  foreach(targets[i]) begin
    if(!legal_da(targets[i]) || occupied[targets[i]] || candidates[targets[i]] ||
       group_members.exists(targets[i]) || $isunknown(expected_pids[i]) ||
       seen_pids.exists(expected_pids[i])) return;
    candidates[targets[i]]=1;
    seen_pids[expected_pids[i]]=1;
  end
  if(sda_in!==1 || scl!==1) begin status=3; return; end
  ccc_write(SETAASA,7'h7e,{},ack);
  if(!ack) begin status=2; return; end
  reserved|=candidates;
  foreach(targets[i]) forget_target(targets[i]);
  identity_group(targets,1,identities,codes,completed,status);
  mismatch=0;
  foreach(codes[i]) if(codes[i]==0) begin
    if(identities[i][63:16]===expected_pids[i]) confirmed[targets[i]]=1;
    else begin codes[i]=8; mismatch=1; end
  end
  if(!status && mismatch) status=8;
endtask

// Ordered private SDR messages. Every message acquires the bus independently.
task automatic sdr_train(input bit [6:0] targets[$],input bit reads[$],
    input int unsigned lengths[$],input longint unsigned offsets[$],
    input int unsigned pointer_bytes[$],input bit lsb_first[$],
    input logic [7:0] outgoing[$],input bit [127:0] allowed,with_data,
    input bit allow_join,input int unsigned max_bytes,attempts,budget,
    output logic [7:0] incoming[$],event_headers[$],event_bytes[$],
    output int unsigned event_lengths[$],event_codes[$],loss_bits[$],event_owners[$],
    output int unsigned counts[$],pointers[$],codes[$],elapsed_ticks[$],
    output int unsigned completed,status,input bit continue_on_target_nack=0);
  bit saw_nack;
  longint unsigned write_bytes,read_bytes;
  int unsigned remaining,pos;
  incoming.delete(); event_headers.delete(); event_bytes.delete();
  event_lengths.delete(); event_codes.delete(); loss_bits.delete(); event_owners.delete();
  counts.delete(); pointers.delete(); codes.delete(); elapsed_ticks.delete();
  completed=0; status=1;
  if(!targets.size() || reads.size()!=targets.size() || lengths.size()!=targets.size() ||
     offsets.size()!=targets.size() || pointer_bytes.size()!=targets.size() ||
     lsb_first.size()!=targets.size() || !attempts || !budget) return;
  write_bytes=0; read_bytes=0;
  foreach(targets[i]) begin
    longint unsigned limit;
    if(!legal_da(targets[i]) || $isunknown({lengths[i],offsets[i],pointer_bytes[i]}) ||
       !lengths[i] || pointer_bytes[i]>4) return;
    if(pointer_bytes[i]) begin
      limit=64'd1<<(8*pointer_bytes[i]);
      if(offsets[i]>=limit || lengths[i]>limit-offsets[i]) return;
    end else if(offsets[i]) return;
    if(reads[i]) read_bytes+=lengths[i];
    else write_bytes+=lengths[i];
    if(write_bytes>outgoing.size() || read_bytes>32'h7fffffff) return;
  end
  if(write_bytes!=outgoing.size()) return;
  foreach(outgoing[i]) if($isunknown(outgoing[i])) return;
  remaining=budget; pos=0;
  foreach(targets[i]) begin
    logic [7:0] tx_q[$],rx_q[$],headers[$],payload[$];
    int unsigned sizes[$],event_status[$],losses[$];
    int unsigned pointer_count,transferred,rc,elapsed;
    if(!remaining) begin status=3; return; end
    if(!reads[i]) tx_q=outgoing[pos:pos+lengths[i]-1];
    sdr_window(pointer_bytes[i]!=0,offsets[i],pointer_bytes[i],lsb_first[i],
               pointer_count,targets[i],reads[i],tx_q,reads[i]?lengths[i]:0,
               allowed,with_data,allow_join,max_bytes,attempts,remaining,
               rx_q,headers,payload,sizes,event_status,losses,transferred,rc,elapsed,
               continue_on_target_nack);
    foreach(rx_q[j]) incoming.push_back(rx_q[j]);
    foreach(headers[j]) begin
      event_headers.push_back(headers[j]); event_owners.push_back(i);
      event_lengths.push_back(sizes[j]); event_codes.push_back(event_status[j]);
      loss_bits.push_back(losses[j]);
    end
    foreach(payload[j]) event_bytes.push_back(payload[j]);
    counts.push_back(transferred); pointers.push_back(pointer_count);
    codes.push_back(rc==8?2:rc); elapsed_ticks.push_back(elapsed);
    if(rc && rc!=8) begin status=rc; return; end
    if(rc==8) saw_nack=1;
    else completed++;
    if(!reads[i]) pos+=lengths[i];
    remaining-=elapsed;
  end
  status=saw_nack?2:0;
endtask


// ENEC and DISEC, with one mask for a broadcast or one per direct target.
task automatic set_events(input bit enable_events,input bit [6:0] targets[$],
    input byte unsigned masks[$],input int unsigned budget,
    output int unsigned completed,status,output logic [7:0] observed_header);
  bit done;
  bit seen[bit [6:0]];
  completed=0; status=1; observed_header='x;
  if(!budget || (targets.size()?masks.size()!=targets.size():masks.size()!=1)) return;
  foreach(masks[i]) if(!masks[i] || (masks[i]&8'hf4)) return;
  foreach(targets[i]) begin
    if(!legal_da(targets[i]) || seen.exists(targets[i])) return;
    seen[targets[i]]=1;
  end
  fork begin
    fork
      begin
        repeat(2) begin
          bit won,ack,mismatch;
          logic broadcast_ack;
          bit [7:0] cmd;
          int unsigned loss,rc;
          logic [7:0] ignored[$];
          resolve_header(8'hfc,observed_header,won,loss);
          if(!won) begin
            event_tail('0,'0,0,0,observed_header,ignored,rc);
            status=rc==5?5:7;
          end else begin
            sample_sdr_header_ack(broadcast_ack);
            ack=broadcast_ack===0;
            status=ack?0:2;
            if(ack) begin
              cmd={targets.size()!=0,6'b0,!enable_events};
              sdr_checked_byte(cmd,1,1,mismatch);
              foreach(masks[i]) begin
                logic target_ack;
                if(mismatch) break;
                if(i<completed) continue;
                if(targets.size()) begin
                  checked_sdr_header({targets[i],1'b0},target_ack,mismatch);
                  if(mismatch) break;
                  ack=target_ack===0;
                end
                if(!ack) begin status=2; break; end
                sdr_checked_byte(masks[i],1,1,mismatch);
                if(mismatch) break;
                completed++;
              end
            end
            if(broadcast_ack!==0) finish_broadcast_nack(broadcast_ack);
            else stop_bus();
          end
          if(!mismatch) break;
          status=SDR_CE1_STATUS;
          if(rst_n!==1 || observed_scl!==1 || sda_in!==1) break;
        end
        done=1;
      end
      repeat(budget) sample_edge();
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done) begin idle(); status=rst_n===1?3:6; end
endtask
