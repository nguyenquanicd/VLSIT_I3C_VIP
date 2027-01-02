// SPDX-License-Identifier: Apache-2.0

function automatic policy_key_t hdr_bt_read_key(input address_t address,input logic [31:0] command);
  return {2'b10,23'b0,command,address};
endfunction

function automatic bit post_hdr_bt_read(input address_t address,input logic [31:0] command,
    const ref bt_bytes_t data,input int unsigned initial_delays=0,
    input bt_block_delays_t block_delays={});
  packet response;
  if(!legal_da(address) || $isunknown(command) || !data.size() ||
     data.size()%2 || data.size()>hdr_bt_max_bytes || $isunknown(initial_delays) ||
     initial_delays>BT_MAX_BLOCK_DELAY_BYTES || block_delays.size()>(data.size()+31)/32) return 0;
  foreach(block_delays[i]) begin
    if($isunknown(block_delays[i]) || block_delays[i]>BT_MAX_BLOCK_DELAY_BYTES) return 0;
  end
  if(block_delays.size() && block_delays[0]>BT_MAX_BLOCK_DELAY_BYTES-initial_delays) return 0;
  foreach(data[i]) if($isunknown(data[i])) return 0;
  response=new();
  response.delay_cycles=initial_delays;
  response.hdr_bt_block_delays=block_delays;
  foreach(data[i]) response.data.push_back(data[i]);
  post_key(hdr_bt_read_key(address,command),response);
  return 1;
endfunction

task automatic sample_hdr_bt_edge(ref bt_samples_t samples);
  @(posedge scl or negedge scl);
  samples.push_back({hdr_bt_sda_in,sda});
endtask

task automatic source_hdr_bt_edge(ref bt_samples_t samples,input time period);
  #(period);
  samples.push_back({hdr_bt_sda_in,sda});
  hdr_bt_scl_out=!hdr_bt_scl_out;
endtask

task automatic sample_hdr_bt_byte(input int lanes,input bt_byte_kind_t kind,
                                  ref bt_samples_t samples,output bt_byte_t value);
  int cursor;
  cursor=samples.size();
  repeat(8/lanes) sample_hdr_bt_edge(samples);
  void'(bt_take_byte(samples,cursor,lanes,kind,value));
endtask

// Parse the first six header bytes before deciding whether to drive the ACK slot.
task automatic hdr_bt_header_target(input logic [7:0] direct_ccc,direct_selector,
                                    output bt_header_t header,output octet_t format,
                                    output bit accepted,output packet response,
                                    output bit pending_read_selected,mapped);
  bt_samples_t samples,preview;
  bt_edges_t transition;
  bt_status_t status;
  int lanes,cursor;
  bit group_address,addressed,pending_match;
  format=0; accepted=0; response=null; pending_read_selected=0; mapped=0;
  if(!hdr_bt_enable) return;
  lanes=bt_header_lanes(hdr_bt_dynamic_format);
  repeat(6*8/lanes) sample_hdr_bt_edge(samples);
  preview=samples;
  bt_pack_byte(8'he1,lanes,BT_TRANSITION_BYTE,0,transition);
  foreach(transition[i]) preview.push_back(transition[i].value);
  cursor=0;
  status=bt_decode_header(preview,cursor,hdr_bt_dynamic_format,0,header);
  if(status!=BT_OK) header='0;
  group_address=assigned && group_addresses[header.address];
  if(mlane_enabled) addressed=lookup_hdr_bt_format(header.address,format);
  else addressed=assigned && (header.address==dynamic_addr || group_address);
  accepted=status==BT_OK &&
           (!header.target_clock || (hdr_bt_target_clock_enable && hdr_bt_half_period>2ps &&
                                     hdr_bt_first_fall_delay>hdr_bt_half_period)) &&
           (!header.crc32 || hdr_bt_crc32_enable);
  if(header.address==7'h7e) begin
    format=common_hdr_bt_format(hdr_bt_dynamic_format);
    accepted=accepted && hdr_bt_ccc_enable && !header.ccc_continue &&
             !header.read_en && header.command[31:24]==0 &&
             !hdr_ccc_prohibited(header.command[7:0]) &&
             (header.command[7:0]!==MLANE_BCAST ||
              (mlane_enabled && mlane_set_length(header.command[15:8],0)>=0)) &&
             (header.command[7:0]===SETXTIME_BCAST || header.command[23:16]==0);
  end else if(header.ccc_continue) begin
    accepted=accepted && addressed && hdr_bt_ccc_enable && !$isunknown(direct_ccc) &&
             bt_supports_ccc(direct_ccc) && direct_ccc[7] &&
             (direct_ccc===SETXTIME_DIRECT ?
               timing_control_enable && header.command[31:8]==0 &&
               valid_timing_subcommand(header.command[7:0]) : header.command==0) &&
             !header.target_clock &&
             (direct_ccc===MLANE_DIRECT ?
                (header.read_en ? can_read_mlane(direct_selector) :
                 mlane_enabled && (!group_address || separate_group_ml) &&
                 mlane_set_length(direct_selector,group_address)>=0) :
                header.read_en==bt_ccc_is_read(direct_ccc)) &&
             bt_query_selector_supported(direct_ccc,direct_selector) &&
             !(header.read_en && group_address) &&
             (!(direct_ccc===SETBRGTGT) || (bridge_enable && !group_address)) &&
             (!(direct_ccc===SETROUTE) || (routing_enable && !group_address)) &&
             (!(direct_ccc inside {[8'h89:8'h8c]}) || length_limits_enable) &&
             (!(direct_ccc inside {8'h9b,8'h9c}) || (!bridge_enable && !routing_enable && group_capacity!=0)) &&
             (direct_ccc!=8'h9b || (!group_address && $countones(group_addresses)<group_capacity));
    if(accepted && header.read_en && !(direct_ccc inside {8'h8b,8'h8c})) begin
      if(direct_ccc===MLANE_DIRECT) begin
        response=read_mlane(direct_selector);
      end else if(direct_ccc===RSTACT_DIRECT) begin
        if(target_reset_enable && rstact_read_supported(direct_selector))
          response=rstact_response(direct_selector);
      end else if(direct_ccc===GETXTIME) begin
        if(timing_control_enable) response=timing_response();
      end else response=read_target_information(direct_ccc,direct_selector);
      accepted=response!=null && response.data.size()!=0;
      if(accepted && direct_ccc===MLANE_DIRECT)
        accepted=response.data.size()+(response.data.size()%2)<=hdr_bt_max_bytes;
    end
  end else begin
    accepted=accepted && addressed && $isunknown(direct_ccc);
    mapped=accepted && register_mode && hdr_bt_windows.exists(header.command);
    if(accepted && header.read_en) begin
      pending_match=!group_address && pending_read_active && pending_read_hdr_bt &&
                    header.address==dynamic_addr && header.command===pending_read_command;
      if(pending_match) begin
        mapped=0;
        accepted=(!length_limits_enable || pending_read_data.size()<=max_read_length) &&
                 pending_read_data.size()+(pending_read_data.size()%2)<=hdr_bt_max_bytes;
      end else if(mapped)
        accepted=!group_address && hdr_bt_windows[header.command].bytes<=hdr_bt_max_bytes &&
                 (!length_limits_enable || max_read_length!=0);
      else accepted=!group_address && by_key.exists(hdr_bt_read_key(header.address,header.command));
    end else if(mapped) begin
      accepted=!register_read_only && !hdr_bt_windows[header.command].read_only;
    end
  end
  sample_hdr_bt_edge(samples);  // Park1 rising edge.
  if(accepted && samples[samples.size()-1][0]===1) begin
    #(hdr_bt_response_delay); sda_out=0; sda_oe=1;
  end else accepted=0;
  if(accepted && header.target_clock) begin
    hdr_bt_scl_out=1; hdr_bt_scl_oe=1;
    source_hdr_bt_edge(samples,hdr_bt_first_fall_delay);
  end else sample_hdr_bt_edge(samples);  // ACK falling edge.
  #1ps; sda_oe=0;
  repeat(8/lanes-2) begin
    if(hdr_bt_scl_oe) source_hdr_bt_edge(samples,hdr_bt_half_period);
    else sample_hdr_bt_edge(samples);
  end
  cursor=0;
  if(accepted) begin
    status=bt_decode_header(samples,cursor,format,group_address,header);
    accepted=status==BT_OK;
    if(accepted && header.read_en) begin
      if(header.ccc_continue) begin
        if(response==null) begin
          logic [15:0] limit;
          limit=(direct_ccc==8'h8c) ? max_read_length : max_write_length;
          response=new();
          response.data.push_back(limit[15:8]);
          response.data.push_back(limit[7:0]);
          if(direct_ccc==8'h8c && bcr[2]) response.data.push_back(max_ibi_length);
        end
        if(response.data.size()%2) response.data.push_back(0);
      end else if(pending_match) begin
        response=take_pending_read();
        pending_read_selected=1;
      end else if(mapped) begin
        hdr_bt_window_t window;
        window=hdr_bt_windows[header.command];
        response=new();
        for(int i=0;i<window.bytes;i++) response.data.push_back(reg_byte(window.base+i));
      end else accepted=take_key(hdr_bt_read_key(header.address,header.command),response);
    end
    if(!accepted && header.target_clock) hdr_bt_scl_oe=0;
  end
endtask

task automatic sample_hdr_bt_write_control(input int lanes,input bit stop_here,
    ref bt_samples_t samples,ref bit data_started,output bt_byte_t control);
  int cursor;
  bit drive_stop;
  cursor=samples.size();
  sample_hdr_bt_edge(samples);
  // Let a concurrent Restart/Exit detector resolve an HDR boundary first.
  #1ps;
  data_started=1;
  drive_stop=stop_here && samples[cursor][0]===1'b1;
  if(drive_stop) begin
    #(hdr_bt_response_delay);
    sda_out=0; sda_oe=1;
  end
  sample_hdr_bt_edge(samples);
  if(drive_stop) begin
    #1ps;
    sda_oe=0;
  end
  repeat(8/lanes-2) sample_hdr_bt_edge(samples);
  void'(bt_take_byte(samples,cursor,lanes,BT_DATA_CONTROL,control));
endtask

task automatic hdr_bt_body_target(input bt_header_t header,input octet_t format,
    ref bit data_started,output bt_bytes_t payload,output bt_status_t status,
    input int expected_bytes=-1,input logic [7:0] message_ccc='x,input int max_window_bytes=-1,
    input octet_t message_selector=0);
  bt_samples_t samples,preview;
  bt_edges_t verify_edges;
  bt_byte_t control,value;
  bit end_data,terminated;
  int lanes;
  int unsigned delayed,valid_bytes;
  int logical_length;
  bit trim_write_pad;
  lanes=bt_data_lanes(format); status=BT_TRUNCATED; valid_bytes=0;
  forever begin
    sample_hdr_bt_write_control(lanes,$isunknown(message_ccc) &&
                                valid_bytes/32>=hdr_bt_write_block_limit,
                                samples,data_started,control);
    if($isunknown(control) || !control[0]) begin status=BT_FRAMING; return; end
    end_data=control[2] || !control[1];
    if(control[1]) begin
      if(!control[2] && control[7:4]!=0) begin status=BT_FRAMING; return; end
      valid_bytes+=control[2]?2*(int'(control[7:4])+1):32;
      if(valid_bytes>hdr_bt_max_bytes) begin status=BT_FRAMING; return; end
      repeat(32) sample_hdr_bt_byte(lanes,BT_DATA_BYTE,samples,value);
    end
    if(end_data) break;
  end
  repeat(5) sample_hdr_bt_byte(lanes,BT_DATA_BYTE,samples,value);
  // Evaluate the checksum before the verification slot is clocked.
  preview=samples;
  bt_pack_byte(8'h01,lanes,BT_TRANSITION_BYTE,0,verify_edges);
  foreach(verify_edges[i]) preview.push_back(verify_edges[i].value);
  status=bt_decode_payload(header,format,preview,payload,terminated,delayed);
  logical_length=bt_ccc_logical_length(message_ccc,payload.size());
  if(status==BT_OK && message_ccc inside {MLANE_BCAST,MLANE_DIRECT}) begin
    bit broadcast,group_match;
    octet_t requested_format;
    broadcast=header.address==7'h7e;
    group_match=!broadcast && group_addresses[header.address];
    logical_length=bt_mlane_set_payload_length(message_selector,payload,group_match);
    requested_format=logical_length>0?payload[0]:8'h00;
    if(logical_length<0 || !expected_bytes || terminated ||
       !mlane_format_allowed(broadcast,group_match,message_selector,requested_format))
      status=BT_FRAMING;
  end
  if(status==BT_OK && bt_ccc_has_endpoint_table(message_ccc)) begin
    int table_length;
    logic [31:0] words[$];
    bridge_targets_t bridges;
    routing_entries_t routes;
    table_length=bt_endpoint_table_length(payload,1);
    if(terminated || table_length<0) status=BT_FRAMING;
    else begin
      for(int i=0;i<table_length;i++) words.push_back({24'b0,payload[i]});
      if(message_ccc==SETBRGTGT) begin
        if(!decode_bridge_targets(header.address,words,bridges) || !valid_bridge_update(bridges))
          status=BT_FRAMING;
      end else if(!decode_routes(header.address,words,routes) || !valid_route_update(routes))
        status=BT_FRAMING;
    end
  end
  if(message_ccc===8'h9b && (terminated || logical_length!=1 || !valid_group_assignment(payload[0])))
    status=BT_FRAMING;
  if(payload.size()>hdr_bt_max_bytes ||
     (max_window_bytes>=0 && payload.size()>max_window_bytes) ||
     (expected_bytes>=0 && (terminated || payload.size()!=expected_bytes)) ||
     (bt_ccc_has_event_mask(message_ccc) && (terminated || logical_length<0)) ||
     (bt_ccc_is_topology(message_ccc) && (terminated || bt_topology_length(message_ccc,payload,1)<0)) ||
     (message_ccc===SETBUSCON && (terminated || payload.size()<2 || $isunknown(payload[0]))) ||
     (message_ccc inside {8'h0a,8'h8a} &&
      (terminated || logical_length<0 || (message_ccc==8'h8a && logical_length==3 && !bcr[2]))))
    status=BT_FRAMING;
  if(status==BT_OK && length_limits_enable && $isunknown(message_ccc) &&
     payload.size()>max_write_length) begin
    trim_write_pad=max_write_length[0] && payload.size()==(int'(max_write_length)+1) &&
                   payload[payload.size()-1]===8'h00;
    if(!trim_write_pad) status=BT_FRAMING;
  end
  sample_hdr_bt_edge(samples);
  if(status==BT_OK && samples[samples.size()-1][0]===1) begin
    #(hdr_bt_response_delay); sda_out=0; sda_oe=1;
  end else if(status==BT_OK) status=BT_FRAMING;
  sample_hdr_bt_edge(samples);
  #1ps; sda_oe=0;
  repeat(8/lanes-2) sample_hdr_bt_edge(samples);
  if(status==BT_OK)
    status=bt_decode_payload(header,format,samples,payload,terminated,delayed);
  if(status==BT_OK) begin
    if(trim_write_pad) void'(payload.pop_back());
    if(terminated) status=BT_TERMINATED;
  end
endtask

// Send target bits ahead of SCL. After termination, drive the next SDA0 bit
// low when present and leave later SDA0 slots to the receiver.
task automatic send_hdr_bt_target_byte(input bt_byte_t value,input int lanes,
    input bt_byte_kind_t kind,input bit verify_phase,output bt_byte_t observed);
  bt_edges_t edges;
  bt_samples_t samples;
  int cursor;
  bit termination_seen;
  bt_pack_byte(value,lanes,kind,verify_phase,edges);
  foreach(edges[i]) begin
    {hdr_bt_sda_out,sda_out}=edges[i].value;
    hdr_bt_sda_oe=edges[i].drive[3:1];
    sda_oe=edges[i].drive[0] && !(termination_seen && kind==BT_DATA_CONTROL);
    if(termination_seen && i==2) begin sda_out=0; sda_oe=1; end
    if(hdr_bt_scl_oe) source_hdr_bt_edge(samples,hdr_bt_half_period);
    else sample_hdr_bt_edge(samples);
    if(kind==BT_DATA_CONTROL && i==1 && samples[i][0]===0) termination_seen=1;
    #1ps;
    if(i+1==edges.size() || !edges[i+1].drive[0]) sda_oe=0;
    if(verify_phase && i==0) begin hdr_bt_sda_oe=0; hdr_bt_scl_oe=0; end
    #1ps;
  end
  hdr_bt_sda_oe=0;
  cursor=0;
  void'(bt_take_byte(samples,cursor,lanes,kind,observed));
endtask

task automatic hdr_bt_read_target(input bt_header_t header,input octet_t format,
    input packet response,output bt_bytes_t sent,output bt_status_t status);
  int lanes,logical_size,wire_size;
  bit terminated;
  logic [31:0] crc;
  bt_byte_t control,observed;
  sent.delete(); status=BT_TRUNCATED;
  logical_size=response.data.size();
  if(length_limits_enable && !header.ccc_continue && logical_size>int'(max_read_length))
    logical_size=int'(max_read_length);
  wire_size=logical_size+(logical_size%2);
  lanes=bt_data_lanes(format); crc=bt_crc_seed(header.crc32);
  #(hdr_bt_response_delay);
  for(int offset=0;offset<wire_size && !terminated;offset+=32) begin
    int count,block_index;
    int unsigned delays;
    block_index=offset/32;
    delays=(block_index==0)?response.delay_cycles:0;
    if(block_index<response.hdr_bt_block_delays.size()) delays+=response.hdr_bt_block_delays[block_index];
    if(!header.disallow_delay) repeat(delays) begin
      control=bt_data_control(0,1,0);
      send_hdr_bt_target_byte(control,lanes,BT_DATA_CONTROL,0,observed);
      if($isunknown(observed) || !observed[0]) begin status=BT_FRAMING; return; end
      if(!observed[1]) begin
        terminated=1;
        crc=bt_crc_byte(header.crc32,crc,observed);
        break;
      end
    end
    if(terminated) break;
    count=wire_size-offset;
    if(count>32) count=32;
    control=bt_data_control(offset+count==wire_size,0,count);
    send_hdr_bt_target_byte(control,lanes,BT_DATA_CONTROL,0,observed);
    if($isunknown(observed) || !observed[0]) begin status=BT_FRAMING; return; end
    terminated=!observed[1];
    crc=bt_crc_byte(header.crc32,crc,observed);
    if(terminated) break;
    for(int i=0;i<32;i++) begin
      bt_byte_t value;
      value=i<count && offset+i<logical_size?response.data[offset+i][7:0]:0;
      send_hdr_bt_target_byte(value,lanes,BT_DATA_BYTE,0,observed);
      if(i<count) begin
        if(offset+i<logical_size) sent.push_back(value);
        crc=bt_crc_byte(header.crc32,crc,value);
      end
    end
  end
  send_hdr_bt_target_byte(bt_crc_control(header.crc32,terminated),lanes,BT_DATA_BYTE,0,observed);
  for(int i=0;i<4;i++) send_hdr_bt_target_byte(crc[8*i+:8],lanes,BT_DATA_BYTE,0,observed);
  send_hdr_bt_target_byte(8'h03,lanes,BT_TRANSITION_BYTE,1,observed);
  if($isunknown(observed[4:0]) || observed[4:2]!=0 || !observed[0]) status=BT_FRAMING;
  else if(observed[1]) status=BT_CRC_UNVERIFIED;
  else status=terminated?BT_TERMINATED:BT_OK;
endtask

// SDA0 framing patterns are shared by HDR-BT and HDR-DDR.
task automatic wait_hdr_boundary(output bit restart,input time min_hold=32ns);
  logic previous_scl,previous_sda;
  int unsigned falls;
  bit possible_restart;
  realtime last_edge;
  previous_scl=scl; previous_sda=sda; last_edge=$realtime;
  restart=0;
  forever begin
    @(scl or sda);
    if(scl!==previous_scl) begin
      if(scl===1 && previous_scl===0 && possible_restart && $realtime-last_edge>=min_hold) begin
        restart=1; return;
      end
      falls=0; possible_restart=0;
    end else if(sda!==previous_sda && scl===0) begin
      if($realtime-last_edge<min_hold || $isunknown({sda,previous_sda})) begin
        falls=0; possible_restart=0;
      end else if(sda===0) begin
        falls++; possible_restart=0;
        if(falls==4) return;
      end else possible_restart=falls==2;
    end
    previous_scl=scl; previous_sda=sda; last_edge=$realtime;
  end
endtask

task automatic receive_hdr_bt_message();
  logic [7:0] direct_ccc,direct_selector;
  direct_ccc='x; direct_selector='x;
  forever begin
    bt_header_t header;
    bt_bytes_t bytes_q;
    octet_t format;
    bit accepted,data_started,body_completed,restart,indicator,pending_read_selected,mapped;
    logic [7:0] message_ccc,message_selector;
    int expected_bytes;
    bt_status_t status;
    packet notice,response;
    fork begin
      fork
        begin
          hdr_bt_header_target(direct_ccc,direct_selector,header,format,accepted,response,
                               pending_read_selected,mapped);
          indicator=header.address==7'h7e && !header.read_en && !header.ccc_continue;
          message_ccc=indicator?header.command[7:0]:(header.ccc_continue?direct_ccc:'x);
          message_selector=indicator?header.command[15:8]:(header.ccc_continue?direct_selector:0);
          expected_bytes=-1;
          if(indicator && message_ccc[7]) expected_bytes=0;
          else if(!header.read_en && message_ccc inside {MLANE_BCAST,MLANE_DIRECT})
            expected_bytes=2*mlane_set_length(message_selector,group_addresses[header.address]);
          else if(message_ccc inside {[8'h02:8'h05],[8'h82:8'h85],8'h2c,8'h9c,
                                      SETXTIME_BCAST,SETXTIME_DIRECT}) expected_bytes=0;
          else if(message_ccc inside {8'h09,8'h89,8'h9b} ||
                  bt_ccc_has_event_mask(message_ccc)) expected_bytes=2;
          if(accepted) begin
            if(header.read_en) begin
              data_started=1;
              hdr_bt_read_target(header,format,response,bytes_q,status);
            end else hdr_bt_body_target(header,format,data_started,bytes_q,status,expected_bytes,
                message_ccc,mapped?int'(hdr_bt_windows[header.command].bytes):-1,message_selector);
            body_completed=1;
          end
          wait(1'b0);
        end
        wait_hdr_boundary(restart);
      join_any
      disable fork;
    end join
    sda_oe=0; hdr_bt_sda_oe=0; hdr_bt_scl_oe=0;
    if(accepted || (header.address==7'h7e && header.read_en && !header.ccc_continue))
      if(header.address==7'h7e) begin
        direct_ccc=(indicator && message_ccc[7] && !data_started)?message_ccc:'x;
        direct_selector=$isunknown(direct_ccc)?'x:message_selector;
      end
    if(accepted && !(indicator && message_ccc[7])) begin
      notice=new();
      notice.address=header.address; notice.write=!header.read_en;
      notice.meta=$isunknown(message_ccc)?32'h40000023:(32'h40000100 | 32'(message_ccc));
      notice.id=header.command;
      notice.side.push_back(format);
      notice.side.push_back(int'(header.crc32));
      if(!$isunknown(message_ccc)) notice.side.push_back(message_selector);
      if(pending_read_selected) notice.side.push_back(response.id);
      if(!body_completed)
        status=(data_started || expected_bytes>0 || bt_ccc_is_topology(message_ccc) ||
                bt_ccc_has_endpoint_table(message_ccc) ||
                (message_ccc inside {8'h0a,8'h8a,SETBUSCON}))?BT_TRUNCATED:BT_OK;
      if(status==BT_OK || status==BT_TERMINATED) begin
        int logical_length;
        logical_length=(!header.read_en && message_ccc inside {MLANE_BCAST,MLANE_DIRECT}) ?
                       bt_mlane_set_payload_length(message_selector,bytes_q,group_addresses[header.address]) :
                       bt_ccc_is_topology(message_ccc) ? bt_topology_length(message_ccc,bytes_q,1) :
                       bt_ccc_has_endpoint_table(message_ccc) ? bt_endpoint_table_length(bytes_q,1) :
                       bt_ccc_logical_length(message_ccc,bytes_q.size(),message_selector);
        foreach(bytes_q[i]) if(i<logical_length) notice.data.push_back(bytes_q[i]);
      end
      notice.count=notice.data.size();
      notice.code=int'(status);
      if(status==BT_OK && !header.read_en && message_ccc inside {MLANE_BCAST,MLANE_DIRECT}) begin
        octet_t requested_format;
        requested_format=notice.data.size()?notice.data[0][7:0]:8'h00;
        if(!apply_mlane_format(indicator,group_addresses[header.address],header.address,
                               message_selector,requested_format))
          notice.code=int'(BT_FRAMING);
      end
      if(mapped) begin
        if(header.read_en) begin
          if(status inside {BT_OK,BT_TERMINATED}) register_reads+=notice.count;
        end else if(status==BT_OK) begin
          foreach(notice.data[i]) registers[hdr_bt_windows[header.command].base+i]=notice.data[i][7:0];
          register_writes+=notice.count;
        end else rejected_writes++;
      end
      if(status==BT_OK && message_ccc==SETBRGTGT) apply_bridge_targets(notice);
      if(status==BT_OK && message_ccc==SETROUTE) apply_routes(notice);
      if(status==BT_OK && message_ccc===GETXTIME) timing_counter_overflow=0;
      if(status==BT_OK && timing_control_enable && message_ccc inside {SETXTIME_BCAST,SETXTIME_DIRECT}) begin
        octet_t subcommand;
        subcommand=indicator?header.command[23:16]:header.command[7:0];
        notice.side.push_back(subcommand);
        if(valid_timing_subcommand(subcommand) && message_selector===0) apply_exchange_timing(subcommand);
        else notice.code=int'(BT_FRAMING);
      end
      if(status==BT_OK && header.read_en && message_ccc===RSTACT_DIRECT)
        reset_escalation=0;
      if(status==BT_OK && header.read_en && message_ccc===GETSTATUS && message_selector===0)
        status_protocol_error=0;
      if(status==BT_OK && message_ccc inside {[8'h02:8'h05],[8'h82:8'h85]})
        apply_activity_hint(2'(message_ccc[6:0]-7'h02));
      if(status==BT_OK && group_capacity) begin
        case(message_ccc)
          8'h9b: begin
            add_group_assignment(bytes_q[0][7:1]);
            advertised_topology.membership_added(bytes_q[0][7:1]);
          end
          8'h9c: begin
            clear_group_assignments(group_addresses[header.address],header.address);
            advertised_topology.membership_reset(header.address);
          end
          8'h2c: begin clear_group_assignments(0,0); advertised_topology.clear(); end
          default: ;
        endcase
      end
      if(status==BT_OK && bt_ccc_has_event_mask(message_ccc))
        apply_target_event_mask(notice.data[0][7:0],!message_ccc[0]);
      if(status==BT_OK && length_limits_enable && message_ccc inside {8'h09,8'h89,8'h0a,8'h8a}) begin
        packet settings;
        settings=new notice;
        settings.meta=32'(message_ccc);
        if(!message_ccc[7]) settings.data.push_front(settings.meta);
        apply_length_limit(settings,!message_ccc[7]);
        if(settings.code) notice.code=int'(BT_FRAMING);
      end
      if(status==BT_OK && bt_ccc_is_topology(message_ccc) &&
         (capture_topology || controller_pass_back_enabled() || (controller_capable() && role_precr_enable))) begin
        packet topology_notice;
        topology_notice=new notice;
        topology_notice.data.push_front(message_ccc);
        receive_topology(topology_notice);
        if(topology_notice.code) notice.code=int'(BT_FRAMING);
      end
      if(status==BT_OK && message_ccc===SETBUSCON && supported_bus_contexts[bytes_q[0]]) begin
        int unsigned context_data_count=0;
        if(hdr_bt_bus_context_data_bytes.exists(bytes_q[0]))
          context_data_count=hdr_bt_bus_context_data_bytes[bytes_q[0]];
        if(bt_has_context_length(bytes_q.size(),context_data_count,bytes_q[bytes_q.size()-1])) begin
          active_bus_contexts[bytes_q[0]]=1;
          if(notice.data.size()>1+context_data_count) void'(notice.data.pop_back());
          notice.count=notice.data.size();
        end else notice.code=int'(BT_FRAMING);
      end
      notify_request(notice);
    end
    if(!restart) begin
      // Match STOP before returning to the SDR decoder.
      wait(scl===1 && sda===1);
      return;
    end
    // Complete the Restart pulse before sampling the next header.
    wait(scl===0);
  end
endtask
