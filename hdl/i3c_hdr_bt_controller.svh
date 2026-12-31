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

task automatic check_hdr_bt_write(input bt_header_t header,input octet_t format,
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

task automatic hdr_bt_write(input address_t address,input octet_t format,
    input logic [31:0] command,input bit crc32,input bt_bytes_t payload,
    input int unsigned cycle_budget,input time exit_hold,
    output int unsigned transferred,output bt_status_t status);
  bt_header_t header,observed_header;
  bt_edges_t encoded;
  bt_samples_t observed;
  bit entered,finished,ack;
  int cursor;
  transferred=0; status=BT_BAD_ARGUMENT;
  if(!legal_da(address) || !valid_hdr_bt_format(format) || payload.size()%2 ||
     !cycle_budget || exit_hold<32ns || (shared_handoff && !controller_role_active)) return;
  foreach(payload[i]) if($isunknown(payload[i])) return;
  if(rst_n!==1) begin status=BT_RESET; return; end
  if(observed_scl!==1 || sda_in!==1) begin status=BT_BUS_BUSY; return; end
  header='0; header.address=address; header.command=command; header.crc32=crc32;
  status=bt_encode_header(header,format,group_members.exists(address),encoded);
  if(status!=BT_OK) return;
  fork begin
    fork
      begin
        check_hdr_bt_write(header,format,status);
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
            if(status==BT_OK) transmit_hdr_bt_write(header,format,payload,transferred,status);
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
  if(rst_n!==1) begin idle(); transferred=0; status=BT_RESET; return; end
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
  if(rst_n!==1) begin idle(); transferred=0; status=BT_RESET; end
endtask
