// SPDX-License-Identifier: Apache-2.0

task automatic sample_hdr_bt_edge(ref bt_samples_t samples);
  @(posedge scl or negedge scl);
  samples.push_back({hdr_bt_sda_in,sda});
endtask

task automatic sample_hdr_bt_byte(input int lanes,input bt_byte_kind_t kind,
                                  ref bt_samples_t samples,output bt_byte_t value);
  int cursor;
  cursor=samples.size();
  repeat(8/lanes) sample_hdr_bt_edge(samples);
  void'(bt_take_byte(samples,cursor,lanes,kind,value));
endtask

// Parse the first six header bytes before deciding whether to drive the ACK slot.
task automatic hdr_bt_header_target(output bt_header_t header,output octet_t format,
                                    output bit accepted);
  bt_samples_t samples,preview;
  bt_edges_t transition;
  bt_status_t status;
  int lanes,cursor;
  bit group_address,addressed;
  format=0; accepted=0;
  if(!hdr_bt_enable || !assigned) return;
  lanes=bt_header_lanes(hdr_bt_dynamic_format);
  repeat(6*8/lanes) sample_hdr_bt_edge(samples);
  preview=samples;
  bt_pack_byte(8'he1,lanes,BT_TRANSITION_BYTE,0,transition);
  foreach(transition[i]) preview.push_back(transition[i].value);
  cursor=0;
  status=bt_decode_header(preview,cursor,hdr_bt_dynamic_format,0,header);
  group_address=group_addresses[header.address];
  if(mlane_enabled) addressed=lookup_hdr_bt_format(header.address,format);
  else addressed=header.address==dynamic_addr || group_address;
  accepted=status==BT_OK && !header.read_en && !header.ccc_continue &&
           addressed && (!header.crc32 || hdr_bt_crc32_enable);
  sample_hdr_bt_edge(samples);  // Park1 rising edge.
  if(accepted && samples[samples.size()-1][0]===1) begin
    #(hdr_bt_response_delay); sda_out=0; sda_oe=1;
  end else accepted=0;
  sample_hdr_bt_edge(samples);  // ACK falling edge.
  #1ps; sda_oe=0;
  repeat(8/lanes-2) sample_hdr_bt_edge(samples);
  cursor=0;
  if(accepted) begin
    status=bt_decode_header(samples,cursor,format,group_address,header);
    accepted=status==BT_OK;
  end
endtask

task automatic hdr_bt_body_target(input bt_header_t header,input octet_t format,
    ref bit data_started,output bt_bytes_t payload,output bt_status_t status);
  bt_samples_t samples,preview;
  bt_edges_t verify_edges;
  bt_byte_t control,value;
  bit end_data,terminated;
  int lanes,cursor;
  int unsigned delayed,valid_bytes;
  lanes=bt_data_lanes(format); status=BT_TRUNCATED;
  // On a header-only transfer, the Exit Pattern ends the enclosing worker.
  sample_hdr_bt_edge(samples);
  data_started=1;
  repeat(8/lanes-1) sample_hdr_bt_edge(samples);
  cursor=0;
  void'(bt_take_byte(samples,cursor,lanes,BT_DATA_CONTROL,control));
  forever begin
    if($isunknown(control) || !control[0]) begin status=BT_FRAMING; return; end
    end_data=control[2] || !control[1];
    if(control[1]) begin
      if(!control[2] && control[7:4]!=0) begin status=BT_FRAMING; return; end
      valid_bytes+=control[2]?2*(int'(control[7:4])+1):32;
      if(valid_bytes>hdr_bt_max_bytes) begin status=BT_FRAMING; return; end
      repeat(32) sample_hdr_bt_byte(lanes,BT_DATA_BYTE,samples,value);
    end
    if(end_data) break;
    sample_hdr_bt_byte(lanes,BT_DATA_CONTROL,samples,control);
  end
  repeat(5) sample_hdr_bt_byte(lanes,BT_DATA_BYTE,samples,value);
  // Evaluate the checksum before the verification slot is clocked.
  preview=samples;
  bt_pack_byte(8'h01,lanes,BT_TRANSITION_BYTE,0,verify_edges);
  foreach(verify_edges[i]) preview.push_back(verify_edges[i].value);
  status=bt_decode_payload(header,format,preview,payload,terminated,delayed);
  if(payload.size()>hdr_bt_max_bytes) status=BT_FRAMING;
  sample_hdr_bt_edge(samples);
  if(status==BT_OK && samples[samples.size()-1][0]===1) begin
    #(hdr_bt_response_delay); sda_out=0; sda_oe=1;
  end else if(status==BT_OK) status=BT_FRAMING;
  sample_hdr_bt_edge(samples);
  #1ps; sda_oe=0;
  repeat(8/lanes-2) sample_hdr_bt_edge(samples);
  if(status==BT_OK)
    status=bt_decode_payload(header,format,samples,payload,terminated,delayed);
  if(status==BT_OK && terminated) status=BT_TERMINATED;
endtask

task automatic receive_hdr_bt_write();
  bt_header_t header;
  bt_bytes_t bytes_q;
  octet_t format;
  bit accepted,data_started,body_completed;
  bt_status_t status;
  packet notice;
  fork begin
    fork
      begin
        hdr_bt_header_target(header,format,accepted);
        if(accepted) begin
          hdr_bt_body_target(header,format,data_started,bytes_q,status);
          body_completed=1;
        end
        wait(1'b0);
      end
      begin
        int falls;
        while(falls<4) begin
          @(negedge sda or posedge scl);
          if(scl===1) falls=0;
          else if(scl===0) falls++;
        end
      end
    join_any
    disable fork;
  end join
  sda_oe=0;
  // Match STOP before returning to the SDR decoder.
  wait(scl===1 && sda===1);
  if(accepted) begin
    notice=new();
    notice.address=header.address; notice.write=1;
    notice.meta=32'h40000023; notice.id=header.command;
    notice.side.push_back(format);
    notice.side.push_back(int'(header.crc32));
    if(!body_completed) status=data_started?BT_TRUNCATED:BT_OK;
    if(status==BT_OK || status==BT_TERMINATED)
      foreach(bytes_q[i]) notice.data.push_back(bytes_q[i]);
    notice.count=notice.data.size();
    notice.code=int'(status);
    notify_request(notice);
  end
endtask
