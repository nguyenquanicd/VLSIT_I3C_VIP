// SPDX-License-Identifier: Apache-2.0

task automatic read_mlane_bytes(input address_t address,input octet_t selector,
    input int unsigned minimum,maximum,output logic [7:0] bytes_q[$],output int unsigned status,
    input mlane_sdr_capture lane_capture=null);
  status=1; bytes_q.delete();
  if(!legal_da(address) || group_members.exists(address) ||
     (shared_handoff && !controller_role_active)) return;
  if(rst_n!==1) begin status=6; return; end
  ccc_read_bytes(MLANE_DIRECT,address,minimum,maximum,bytes_q,status,1,selector,1,lane_capture);
endtask

task automatic read_hdr_bt_formats(input address_t address,output ml_formats_t formats,
                                  output int unsigned status);
  logic [7:0] bytes_q[$];
  formats='0;
  read_mlane_bytes(address,ML_FORMATS,2,256,bytes_q,status);
  if(status) return;
  if(bytes_q.size()%2) begin status=5; return; end
  for(int i=0;i<bytes_q.size();i+=2) if(bytes_q[i]==ML_HDR_BT) begin
    if(!valid_hdr_bt_format(bytes_q[i+1]) || formats[bytes_q[i+1]]) begin
      status=5; formats='0; return;
    end
    formats[bytes_q[i+1]]=1;
  end
endtask

task automatic read_hdr_bt_format(input address_t address,output octet_t format,
                                 output int unsigned status,input mlane_sdr_capture lane_capture=null);
  logic [7:0] bytes_q[$];
  format=0;
  read_mlane_bytes(address,ML_HDR_BT,1,1,bytes_q,status,lane_capture);
  if(!status) begin
    if(!valid_hdr_bt_format(bytes_q[0])) status=5;
    else format=bytes_q[0];
  end
endtask

task automatic probe_hdr_bt_lanes(input address_t address,input octet_t requested_format,
    output octet_t observed_format,output bit [3:1] matched_lanes,output int unsigned status);
  mlane_sdr_capture samples;
  bit [3:1] required_lanes;
  observed_format=0; matched_lanes='0; status=1;
  if(!valid_hdr_bt_format(requested_format)) return;
  samples=new();
  read_hdr_bt_format(address,observed_format,status,samples);
  if(status) return;
  for(int lane=1;lane<=3;lane++)
    matched_lanes[lane]=samples.lane_data[lane]===observed_format && samples.lane_t[lane]===0;
  required_lanes=hdr_bt_extra_lanes(requested_format);
  if((matched_lanes & required_lanes)!=required_lanes) status=17;
endtask

task automatic read_group_ml_capability(input address_t address,
    output bit separate,output int unsigned assigned_count,status);
  logic [7:0] bytes_q[$];
  separate=0; assigned_count=0;
  read_mlane_bytes(address,ML_GROUP_CAPS,1,1,bytes_q,status);
  if(!status) begin
    if(bytes_q[0][1]) status=5;
    else begin separate=bytes_q[0][0]; assigned_count=int'(bytes_q[0][5:2]); end
  end
endtask

task automatic read_group_ml_report(input address_t address,
    output ml_group_formats_t formats,output int unsigned slot_count,status);
  logic [7:0] bytes_q[$];
  bit empty_seen;
  bit [127:0] seen_bt;
  formats.delete(); slot_count=0;
  read_mlane_bytes(address,ML_GROUP_REPORT,1,766,bytes_q,status);
  if(status) return;
  slot_count=int'(bytes_q[0]);
  if((bytes_q.size()-1)%3 || bytes_q.size()>1+3*slot_count) begin status=5; return; end
  for(int i=1;i<bytes_q.size();i+=3) begin
    ml_group_format_t entry;
    entry={bytes_q[i][6:0],bytes_q[i+1],bytes_q[i+2]};
    if(bytes_q[i]==0) begin
      if(entry.mode || entry.format) begin status=5; break; end
      empty_seen=1;
    end else if(bytes_q[i][7] || !legal_da(entry.addr) || empty_seen) begin
      status=5; break;
    end else if(entry.mode==ML_HDR_BT) begin
      if(seen_bt[entry.addr] || !valid_hdr_bt_format(entry.format)) begin status=5; break; end
      seen_bt[entry.addr]=1;
      formats.push_back(entry);
    end
  end
  if(bytes_q.size()!=1+3*slot_count && !empty_seen) status=5;
  if(status) begin formats.delete(); slot_count=0; end
endtask

task automatic write_mlane_bytes(input bit broadcast,input address_t address,
    input octet_t selector,input payload_t bytes_q,output int unsigned status);
  logic ack;
  bit broadcast_ack;
  octet_t opcode;
  status=1;
  if((!broadcast && !legal_da(address)) || (shared_handoff && !controller_role_active)) return;
  if(rst_n!==1) begin status=6; return; end
  if(observed_scl!==1 || sda_in!==1) begin status=3; return; end
  opcode=broadcast?MLANE_BCAST:MLANE_DIRECT;
  repeat(2) begin
    bit mismatch;
    retry_header(8'hfc,4,broadcast_ack);
    if(!broadcast_ack) begin status=11; return; end
    sdr_checked_byte(opcode,1,1,mismatch);
    if(!mismatch) sdr_checked_byte(selector,1,1,mismatch);
    ack=0;
    if(!mismatch && !broadcast) checked_sdr_header({address,1'b0},ack,mismatch);
    status=ack===0?0:(ack===1?2:5);
    if(!mismatch && !status) foreach(bytes_q[i]) begin
      sdr_checked_byte(bytes_q[i],1,1,mismatch);
      if(mismatch) break;
    end
    stop_bus();
    if(!mismatch) return;
    status=SDR_CE1_STATUS;
    if(rst_n!==1 || observed_scl!==1 || sda_in!==1) return;
  end
endtask

task automatic reset_hdr_bt_lanes(input bit broadcast,input address_t address,
                                 output int unsigned status);
  status=1;
  if(!broadcast && group_members.exists(address)) return;
  write_mlane_bytes(broadcast,address,ML_RESET,{},status);
endtask

task automatic configure_hdr_bt_lanes(input bit broadcast,input address_t addresses[$],
    input octet_t format,output int unsigned confirmed,status,input bit check_connectivity=0);
  bit [127:0] seen;
  ml_formats_t formats;
  octet_t observed;
  confirmed=0; status=1;
  if(!valid_hdr_bt_format(format) || !addresses.size() || (!broadcast && addresses.size()!=1)) return;
  foreach(addresses[i]) begin
    if(!legal_da(addresses[i]) || group_members.exists(addresses[i]) || seen[addresses[i]]) return;
    seen[addresses[i]]=1;
  end
  foreach(addresses[i]) begin
    read_hdr_bt_formats(addresses[i],formats,status);
    if(status) return;
    if(!formats[format]) begin status=15; return; end
    if(check_connectivity && hdr_bt_extra_lanes(format)) begin
      bit [3:1] matched;
      probe_hdr_bt_lanes(addresses[i],format,observed,matched,status);
      if(status) return;
    end else if(!broadcast) begin
      read_hdr_bt_format(addresses[i],observed,status);
      if(status) return;
    end
    // A change of bus coding requires the complete participant list.
    if(!broadcast && observed[7:3]!=format[7:3]) begin status=15; return; end
  end
  write_mlane_bytes(broadcast,addresses[0],ML_HDR_BT,{format},status);
  if(status) return;
  foreach(addresses[i]) begin
    read_hdr_bt_format(addresses[i],observed,status);
    if(status) return;
    if(observed!=format) begin status=16; return; end
    confirmed++;
  end
endtask

task automatic configure_group_hdr_bt_lanes(input address_t group_addr,input octet_t format,
                                          output int unsigned confirmed,status,
                                          input bit check_connectivity=0);
  bit [127:0] members;
  confirmed=0; status=1;
  if(!valid_hdr_bt_format(format) || !group_members.exists(group_addr)) return;
  members=group_members[group_addr];
  if(!members) return;
  for(int i=0;i<128;i++) if(members[i]) begin
    bit separate;
    int unsigned assigned_count;
    ml_formats_t capabilities;
    octet_t unicast_format;
    read_group_ml_capability(i[6:0],separate,assigned_count,status);
    if(status) return;
    if(!separate || !assigned_count) begin status=15; return; end
    read_hdr_bt_formats(i[6:0],capabilities,status);
    if(status) return;
    if(check_connectivity && hdr_bt_extra_lanes(format)) begin
      bit [3:1] matched;
      probe_hdr_bt_lanes(i[6:0],format,unicast_format,matched,status);
    end else read_hdr_bt_format(i[6:0],unicast_format,status);
    if(status) return;
    if(!capabilities[format] || unicast_format[7:3]!=format[7:3]) begin status=15; return; end
  end
  write_mlane_bytes(0,group_addr,ML_HDR_BT,{format},status);
  if(status) return;
  for(int i=0;i<128;i++) if(members[i]) begin
    ml_group_formats_t configured;
    int unsigned slot_count;
    bit group_matches;
    read_group_ml_report(i[6:0],configured,slot_count,status);
    if(status) return;
    foreach(configured[j])
      if(configured[j].addr==group_addr && configured[j].format==format) group_matches=1;
    if(!group_matches) begin status=16; return; end
    confirmed++;
  end
endtask
