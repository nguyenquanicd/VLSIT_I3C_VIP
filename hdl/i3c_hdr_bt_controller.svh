// SPDX-License-Identifier: Apache-2.0

task automatic drive_hdr_bt_edges(const ref bt_edges_t edges,output bt_samples_t samples);
  samples.delete();
  foreach(edges[i]) begin
    {hdr_bt_sda_out,sda_out}=edges[i].value;
    {hdr_bt_sda_oe,sda_oe}=edges[i].drive;
    tick();
    samples.push_back({hdr_bt_sda_in,sda_in});
    scl=!scl;
    // Sample before the edge, retain hold time, then release for the peer.
    #1ps;
    if(i+1==edges.size() || !edges[i+1].drive[0]) sda_oe=0;
    #1ps;
  end
  hdr_bt_sda_oe=0;
endtask

task automatic hdr_bt_exit_bus(input time hold_time);
  scl=0; sda_out=1; sda_oe=1; hdr_bt_sda_oe=0;
  #(hold_time);
  for(int i=0;i<4;i++) begin
    sda_out=0; #(hold_time);
    if(i!=3) begin sda_out=1; #(hold_time); end
  end
  stop_bus();
endtask

task automatic check_hdr_bt_capability(input bt_header_t header,input octet_t format,
                                 output bt_status_t status);
  bit [127:0] recipients;
  status=BT_CAPABILITY;
  recipients='0;
  if(group_members.exists(header.address)) recipients=group_members[header.address];
  else recipients[header.address]=1;
  if(!recipients) return;
  for(int i=0;i<128;i++) if(recipients[i]) begin
    logic [7:0] caps[$];
    int unsigned rc;
    ccc_read_bytes(GETCAPS,i[6:0],2,4,caps,rc,0,0,1);
    if(rc || !caps[0][3]) return;
    if(header.crc32 && (caps.size()<3 || !caps[2][5])) return;
    begin
      bit separate;
      int unsigned group_count;
      separate=0;
      if(group_members.exists(header.address)) begin
        read_group_ml_capability(i[6:0],separate,group_count,rc);
        if(rc && rc!=2) return;
      end
      if(separate) begin
        ml_group_formats_t configured;
        int unsigned slots;
        bit found;
        read_group_ml_report(i[6:0],configured,slots,rc);
        if(rc) return;
        foreach(configured[j])
          if(configured[j].addr==header.address && configured[j].format==format) found=1;
        if(!found) return;
      end else begin
        octet_t active_format;
        read_hdr_bt_format(i[6:0],active_format,rc);
        if((rc && rc!=2) || active_format!=format) return;
      end
    end
  end
  status=BT_OK;
endtask

task automatic transmit_hdr_bt_write(input bt_header_t header,input octet_t format,
    const ref bt_bytes_t payload,output int unsigned transferred,output bt_status_t status);
  bt_edges_t edges;
  bt_samples_t samples;
  bt_byte_t control,verify_byte;
  logic [31:0] crc;
  int lanes,cursor;
  bit terminated;
  transferred=0; status=BT_OK;
  if(!payload.size()) return;
  lanes=bt_data_lanes(format); crc=bt_crc_seed(header.crc32);
  for(int offset=0;offset<payload.size();offset+=32) begin
    int count;
    count=payload.size()-offset;
    if(count>32) count=32;
    edges.delete();
    control=bt_data_control(offset+count==payload.size(),0,count);
    bt_pack_byte(control,lanes,BT_DATA_CONTROL,0,edges);
    drive_hdr_bt_edges(edges,samples); cursor=0;
    if(!bt_take_byte(samples,cursor,lanes,BT_DATA_CONTROL,control) ||
       $isunknown(control) || !control[0]) begin status=BT_FRAMING; return; end
    terminated=!control[1];
    crc=bt_crc_byte(header.crc32,crc,control);
    if(terminated) break;
    edges.delete();
    for(int i=0;i<32;i++) begin
      bt_byte_t value;
      value=i<count?payload[offset+i]:0;
      bt_pack_byte(value,lanes,BT_DATA_BYTE,0,edges);
      if(i<count) crc=bt_crc_byte(header.crc32,crc,value);
    end
    drive_hdr_bt_edges(edges,samples);
    transferred+=count;
  end
  edges.delete();
  bt_pack_byte(bt_crc_control(header.crc32,terminated),lanes,BT_DATA_BYTE,0,edges);
  for(int i=0;i<4;i++) bt_pack_byte(crc[8*i+:8],lanes,BT_DATA_BYTE,0,edges);
  bt_pack_byte(8'h03,lanes,BT_TRANSITION_BYTE,0,edges);
  drive_hdr_bt_edges(edges,samples);
  cursor=samples.size()-8/lanes;
  if(!bt_take_byte(samples,cursor,lanes,BT_TRANSITION_BYTE,verify_byte) ||
     $isunknown(verify_byte[4:0]) || !verify_byte[0] || verify_byte[4:2]!=0) status=BT_FRAMING;
  else if(verify_byte[1]) status=BT_CRC_UNVERIFIED;
  else if(terminated) status=BT_TERMINATED;
endtask

// Clock a target-driven byte, with controller ownership only at protocol slots.
task automatic clock_hdr_bt_receive(input int lanes,input bt_byte_kind_t kind,
    input bit take_sda0,confirm_crc,verify_phase,
    ref bt_samples_t samples,output bt_byte_t value);
  int cursor;
  cursor=samples.size();
  for(int i=0;i<8/lanes;i++) begin
    sda_out=0; hdr_bt_sda_out=0;
    sda_oe=i>0 && (take_sda0 || (verify_phase && (i>1 || confirm_crc)));
    hdr_bt_sda_oe='0;
    if(verify_phase && i>0)
      for(int lane=1;lane<lanes;lane++) hdr_bt_sda_oe[lane]=1;
    tick();
    samples.push_back({hdr_bt_sda_in,sda_in});
    scl=!scl;
    #2ps;
  end
  sda_oe=0; hdr_bt_sda_oe=0;
  void'(bt_take_byte(samples,cursor,lanes,kind,value));
endtask

task automatic receive_hdr_bt_read(input bt_header_t header,input octet_t format,
    input int unsigned max_bytes,max_delay_bytes,output bt_bytes_t payload,output bt_status_t status);
  bt_samples_t samples,preview;
  bt_edges_t verify_edges;
  bt_byte_t control,value;
  bt_bytes_t received;
  int lanes;
  int unsigned transferred,delayed,consecutive_delays;
  bit last_block,terminated,verified;
  payload.delete(); status=BT_OK;
  lanes=bt_data_lanes(format);
  while(!last_block && !terminated) begin
    clock_hdr_bt_receive(lanes,BT_DATA_CONTROL,transferred>=max_bytes ||
                         (consecutive_delays!=0 && consecutive_delays>=max_delay_bytes),
                         0,0,samples,control);
    if($isunknown(control) || !control[0]) begin status=BT_FRAMING; return; end
    terminated=!control[1];
    if(terminated) break;
    if((^control[7:2])!==1) begin status=BT_FRAMING; return; end
    last_block=control[2];
    if(!last_block) begin
      if(control[7:5]!=0 || (control[4] && header.disallow_delay)) begin status=BT_FRAMING; return; end
      if(control[4]) begin consecutive_delays++; continue; end
    end
    consecutive_delays=0;
    transferred+=last_block?2*(int'(control[7:4])+1):32;
    repeat(32) clock_hdr_bt_receive(lanes,BT_DATA_BYTE,0,0,0,samples,value);
  end
  repeat(5) clock_hdr_bt_receive(lanes,BT_DATA_BYTE,0,0,0,samples,value);
  preview=samples;
  bt_pack_byte(8'h01,lanes,BT_TRANSITION_BYTE,0,verify_edges);
  foreach(verify_edges[i]) preview.push_back(verify_edges[i].value);
  status=bt_decode_payload(header,format,preview,received,terminated,delayed);
  verified=status==BT_OK;
  clock_hdr_bt_receive(lanes,BT_TRANSITION_BYTE,0,verified,1,samples,value);
  if(!verified) return;
  status=bt_decode_payload(header,format,samples,received,terminated,delayed);
  if(status!=BT_OK) return;
  foreach(received[i]) if(i<max_bytes) payload.push_back(received[i]);
  if(received.size()>max_bytes) status=BT_READ_LIMIT;
  else if(terminated) status=BT_TERMINATED;
endtask

task automatic run_hdr_bt_message(input address_t address,input octet_t format,
    input logic [31:0] command,input bit crc32,read_en,allow_delay,input bt_bytes_t payload,
    input int unsigned max_bytes,cycle_budget,max_delay_bytes,input time exit_hold,
    output bt_bytes_t received,output int unsigned transferred,output bt_status_t status);
  bt_header_t header,observed_header;
  bt_edges_t encoded;
  bt_samples_t observed;
  bit entered,finished,ack;
  int cursor;
  transferred=0; received.delete(); status=BT_BAD_ARGUMENT;
  if(!legal_da(address) || !valid_hdr_bt_format(format) || payload.size()%2 ||
     (read_en && (group_members.exists(address) || !max_bytes || max_bytes%2)) ||
     !cycle_budget || exit_hold<32ns || (shared_handoff && !controller_role_active)) return;
  foreach(payload[i]) if($isunknown(payload[i])) return;
  if(rst_n!==1) begin status=BT_RESET; return; end
  if(observed_scl!==1 || sda_in!==1) begin status=BT_BUS_BUSY; return; end
  header='0; header.address=address; header.command=command; header.crc32=crc32;
  header.read_en=read_en; header.disallow_delay=read_en && !allow_delay;
  status=bt_encode_header(header,format,group_members.exists(address),encoded);
  if(status!=BT_OK) return;
  fork begin
    fork
      begin
        check_hdr_bt_capability(header,format,status);
        if(status==BT_OK) begin
          const octet_t enter_bt=8'h23;
          retry_header(8'hfc,4,ack);
          if(!ack) status=BT_NACK;
          else begin
            for(int j=7;j>=0;j--) sdr(enter_bt[j],1);
            sdr(~^enter_bt,1);
            entered=1;
            drive_hdr_bt_edges(encoded,observed); cursor=0;
            status=bt_decode_header(observed,cursor,format,group_members.exists(address),observed_header);
            if(status==BT_OK) begin
              if(read_en) receive_hdr_bt_read(header,format,max_bytes,max_delay_bytes,received,status);
              else transmit_hdr_bt_write(header,format,payload,transferred,status);
            end
          end
        end
        finished=1;
      end
      repeat(cycle_budget) sample_edge();
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!finished) status=BT_TIMEOUT;
  if(rst_n!==1) begin idle(); transferred=0; received.delete(); status=BT_RESET; return; end
  fork begin
    fork
      begin
        if(entered) hdr_bt_exit_bus(exit_hold);
        else if(!finished) stop_bus();
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(rst_n!==1) begin idle(); transferred=0; received.delete(); status=BT_RESET; end
endtask

task automatic hdr_bt_write(input address_t address,input octet_t format,
    input logic [31:0] command,input bit crc32,input bt_bytes_t payload,
    input int unsigned cycle_budget,input time exit_hold,
    output int unsigned transferred,output bt_status_t status);
  bt_bytes_t ignored;
  run_hdr_bt_message(address,format,command,crc32,0,0,payload,0,cycle_budget,0,exit_hold,
                     ignored,transferred,status);
endtask

task automatic hdr_bt_read(input address_t address,input octet_t format,
    input logic [31:0] command,input bit crc32,allow_delay,
    input int unsigned max_bytes,cycle_budget,input time exit_hold,
    output bt_bytes_t payload,output bt_status_t status,input int unsigned max_delay_bytes='1);
  int unsigned ignored;
  run_hdr_bt_message(address,format,command,crc32,1,allow_delay && max_delay_bytes!=0,{},
                     max_bytes,cycle_budget,max_delay_bytes,exit_hold,payload,ignored,status);
endtask
