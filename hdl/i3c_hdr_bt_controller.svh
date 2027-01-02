// SPDX-License-Identifier: Apache-2.0

task automatic drive_hdr_bt_edges(const ref bt_edges_t edges,output bt_samples_t samples,
    input bit data_control=0);
  bit terminated;
  samples.delete();
  foreach(edges[i]) begin
    {hdr_bt_sda_out,sda_out}=edges[i].value;
    {hdr_bt_sda_oe,sda_oe}=edges[i].drive;
    // After the High-Z slot, drive the next SDA0 bit low on single/dual lane.
    if(data_control && terminated && i==2) sda_out=0;
    tick();
    samples.push_back({hdr_bt_sda_in,sda_in});
    if(data_control && i==1) terminated=sda_in===1'b0;
    scl=!scl;
    // Sample before the edge, retain hold time, then release for the peer.
    #1ps;
    if(i+1==edges.size() || !edges[i+1].drive[0]) sda_oe=0;
    #1ps;
  end
  hdr_bt_sda_oe=0;
endtask

task automatic wait_hdr_bt_edge(input bit rising,output bit edge_seen);
  edge_seen=0;
  fork begin
    fork
      begin
        if(rising) @(posedge observed_scl);
        else @(negedge observed_scl);
        edge_seen=observed_scl===rising;
      end
      #(hdr_bt_clock_timeout);
    join_any
    disable fork;
  end join
endtask

task automatic clocked_hdr_bt_header(const ref bt_edges_t edges,input int lanes,
                                     output bt_samples_t samples,output bt_status_t status);
  int ack_slot;
  bit edge_seen;
  samples.delete(); status=BT_OK;
  ack_slot=edges.size()-8/lanes+1;
  foreach(edges[i]) begin
    {hdr_bt_sda_out,sda_out}=edges[i].value;
    {hdr_bt_sda_oe,sda_oe}=edges[i].drive;
    if(i==ack_slot) begin
      tick();
      if(sda_in===0) hdr_bt_clock_released=1;
    end
    if(hdr_bt_clock_released) begin
      wait_hdr_bt_edge(i%2==0,edge_seen);
      if(!edge_seen) begin status=BT_CLOCK_TIMEOUT; break; end
      samples.push_back({hdr_bt_sda_in,sda_in});
    end else begin
      if(i!=ack_slot) tick();
      samples.push_back({hdr_bt_sda_in,sda_in});
      scl=!scl;
    end
    #1ps;
    if(i+1==edges.size() || !edges[i+1].drive[0]) sda_oe=0;
    #1ps;
  end
  hdr_bt_sda_oe=0; sda_oe=0;
endtask

task automatic prepare_hdr_bt_boundary(input time hold_time);
  if(hdr_bt_clock_released) begin
    scl=observed_scl===0?0:1;
    hdr_bt_clock_released=0;
    #(hold_time);
  end
  scl=0; hdr_bt_sda_oe=0;
  #(hold_time);
  sda_out=1; sda_oe=1;
  #(hold_time);
endtask

task automatic hdr_bt_restart_bus(input time hold_time);
  prepare_hdr_bt_boundary(hold_time);
  repeat(2) begin
    sda_out=0; #(hold_time); sda_out=1; #(hold_time);
  end
  scl=1; #(hold_time); scl=0; #(hold_time);
endtask

task automatic hdr_bt_exit_bus(input time hold_time);
  prepare_hdr_bt_boundary(hold_time);
  for(int i=0;i<4;i++) begin
    sda_out=0; #(hold_time);
    if(i!=3) begin sda_out=1; #(hold_time); end
  end
  stop_bus();
endtask

typedef bit [127:0] bt_group_map_t[address_t];

function automatic bit hdr_bt_changes_groups(input logic [7:0] opcode,input bt_message_t message);
  return (opcode===8'h2c && message.header.address==7'h7e && !message.header.read_en) ||
         ((opcode inside {8'h9b,8'h9c}) && message.header.ccc_continue);
endfunction

function automatic void apply_hdr_bt_group_change(ref bt_group_map_t groups,
    input logic [7:0] opcode,input bt_message_t message);
  address_t address;
  address=message.header.address;
  case(opcode)
    8'h9b: groups[message.write_bytes[0][7:1]][address]=1;
    8'h9c: begin
      if(groups.exists(address)) groups.delete(address);
      else foreach(groups[g]) begin
        groups[g][address]=0;
        if(!groups[g]) groups.delete(g);
      end
    end
    8'h2c: groups.delete();
    default: ;
  endcase
endfunction

task automatic check_hdr_bt_broadcast_group_reset(output bt_status_t status);
  bit [127:0] members;
  status=BT_CAPABILITY;
  foreach(group_members[g]) members|=group_members[g];
  for(int i=0;i<128;i++) if(members[i]) begin
    logic [7:0] caps[$];
    int unsigned rc;
    ccc_read_bytes(GETCAPS,i[6:0],2,4,caps,rc,0,0,1);
    if(rc || caps.size()<4 || !caps[0][3] || !caps[1][5:4] || !caps[3][3]) return;
  end
  status=BT_OK;
endtask

task automatic check_hdr_bt_capability(input bt_header_t header,input octet_t format,
    output bt_status_t status,input bit require_ccc,require_groups,
    const ref bt_group_map_t planned,input bit check_current_format=1,
    input bit mlane_set=0,input octet_t requested_format=0);
  bit [127:0] recipients;
  status=BT_CAPABILITY;
  if(planned.exists(header.address)) recipients=planned[header.address];
  else recipients[header.address]=1;
  if(!recipients) return;
  for(int i=0;i<128;i++) if(recipients[i]) begin
    logic [7:0] caps[$];
    int unsigned rc;
    ccc_read_bytes(GETCAPS,i[6:0],2,4,caps,rc,0,0,1);
    if(rc || !caps[0][3] || (require_ccc && (caps.size()<4 || !caps[3][3])) ||
       (require_groups && !caps[1][5:4])) return;
    if(header.crc32 && (caps.size()<3 || !caps[2][5])) return;
    if(mlane_set || !check_current_format) begin
      ml_formats_t supported_formats;
      read_hdr_bt_formats(i[6:0],supported_formats,rc);
      if(rc || !supported_formats[requested_format]) return;
    end
    begin
      bit separate;
      int unsigned group_count;
      separate=0;
      if(planned.exists(header.address)) begin
        read_group_ml_capability(i[6:0],separate,group_count,rc);
        if(rc && rc!=2) return;
        if(mlane_set && (rc || !separate)) return;
      end
      if(!check_current_format) continue;
      if(separate && group_members.exists(header.address) &&
         group_members[header.address][i]) begin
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
        if(rc && rc!=2) return;
        if(separate) active_format=common_hdr_bt_format(active_format);
        if(active_format!=format) return;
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
    drive_hdr_bt_edges(edges,samples,1); cursor=0;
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
    ref bt_samples_t samples,output bt_byte_t value,output bit complete_byte);
  int cursor;
  cursor=samples.size(); complete_byte=0;
  for(int i=0;i<8/lanes;i++) begin
    sda_out=0; hdr_bt_sda_out=0;
    sda_oe=i>0 && (take_sda0 || (verify_phase && (i>1 || confirm_crc)));
    hdr_bt_sda_oe='0;
    if(verify_phase && i>0)
      for(int lane=1;lane<lanes;lane++) hdr_bt_sda_oe[lane]=1;
    if(hdr_bt_clock_released) begin
      bit edge_seen;
      wait_hdr_bt_edge(i%2==0,edge_seen);
      if(!edge_seen) begin sda_oe=0; hdr_bt_sda_oe=0; return; end
      samples.push_back({hdr_bt_sda_in,sda_in});
      if(verify_phase && i==0) begin scl=1; hdr_bt_clock_released=0; end
    end else begin
      tick();
      samples.push_back({hdr_bt_sda_in,sda_in});
      scl=!scl;
    end
    #2ps;
  end
  sda_oe=0; hdr_bt_sda_oe=0;
  complete_byte=bt_take_byte(samples,cursor,lanes,kind,value);
endtask

task automatic receive_hdr_bt_read(input bt_header_t header,input octet_t format,
    input int unsigned max_bytes,max_delay_bytes,output bt_bytes_t payload,output bt_status_t status);
  bt_samples_t samples,preview;
  bt_edges_t verify_edges;
  bt_byte_t control,value;
  bt_bytes_t received;
  int lanes;
  int unsigned transferred,delayed,consecutive_delays;
  bit last_block,terminated,verified,received_byte;
  payload.delete(); status=BT_OK;
  transferred=0; consecutive_delays=0;
  lanes=bt_data_lanes(format);
  while(!last_block && !terminated) begin
    clock_hdr_bt_receive(lanes,BT_DATA_CONTROL,transferred>=max_bytes ||
                         (consecutive_delays!=0 && consecutive_delays>=max_delay_bytes),
                         0,0,samples,control,received_byte);
    if(!received_byte) begin status=BT_CLOCK_TIMEOUT; return; end
    if($isunknown(control) || !control[0]) begin status=BT_FRAMING; return; end
    terminated=!control[1];
    if(terminated) break;
    if((^control[7:2])!==1) begin status=BT_FRAMING; return; end
    last_block=control[2];
    if(!last_block) begin
      if(control[7:5]!=0 || (control[4] && header.disallow_delay)) begin status=BT_FRAMING; return; end
      if(control[4]) begin
        consecutive_delays++;
        if(consecutive_delays>BT_MAX_BLOCK_DELAY_BYTES) begin status=BT_FRAMING; return; end
        continue;
      end
    end
    consecutive_delays=0;
    transferred+=last_block?2*(int'(control[7:4])+1):32;
    repeat(32) begin
      clock_hdr_bt_receive(lanes,BT_DATA_BYTE,0,0,0,samples,value,received_byte);
      if(!received_byte) begin status=BT_CLOCK_TIMEOUT; return; end
    end
  end
  repeat(5) begin
    clock_hdr_bt_receive(lanes,BT_DATA_BYTE,0,0,0,samples,value,received_byte);
    if(!received_byte) begin status=BT_CLOCK_TIMEOUT; return; end
  end
  preview=samples;
  bt_pack_byte(8'h01,lanes,BT_TRANSITION_BYTE,0,verify_edges);
  foreach(verify_edges[i]) preview.push_back(verify_edges[i].value);
  status=bt_decode_payload(header,format,preview,received,terminated,delayed);
  verified=status==BT_OK;
  clock_hdr_bt_receive(lanes,BT_TRANSITION_BYTE,0,verified,1,samples,value,received_byte);
  if(!received_byte) begin status=BT_CLOCK_TIMEOUT; return; end
  if(!verified) return;
  status=bt_decode_payload(header,format,samples,received,terminated,delayed);
  if(status!=BT_OK) return;
  foreach(received[i]) if(i<max_bytes) payload.push_back(received[i]);
  if(received.size()>max_bytes) status=BT_READ_LIMIT;
  else if(terminated) status=BT_TERMINATED;
endtask

task automatic execute_hdr_bt_message(input bt_message_t request,
                                     output bt_message_result_t result);
  bt_header_t observed;
  bt_edges_t edges;
  bt_samples_t samples;
  int cursor;
  result.read_bytes.delete(); result.transferred=0;
  result.status=bt_encode_header(request.header,request.format,
                                group_members.exists(request.header.address),edges);
  if(result.status!=BT_OK) return;
  if(request.header.target_clock) begin
    clocked_hdr_bt_header(edges,bt_header_lanes(request.format),samples,result.status);
    if(result.status!=BT_OK) return;
  end else drive_hdr_bt_edges(edges,samples);
  cursor=0;
  result.status=bt_decode_header(samples,cursor,request.format,
                                 group_members.exists(request.header.address),observed);
  // The Direct CCC termination marker is deliberately left unacknowledged.
  if(request.header.address==7'h7e && request.header.read_en) begin
    if(result.status==BT_NACK) result.status=BT_OK;
    else if(result.status==BT_OK) result.status=BT_FRAMING;
    return;
  end
  if(result.status!=BT_OK) return;
  if(request.header.read_en)
    receive_hdr_bt_read(request.header,request.format,request.max_read_bytes,
                        request.max_delay_bytes,result.read_bytes,result.status);
  else transmit_hdr_bt_write(request.header,request.format,request.write_bytes,
                             result.transferred,result.status);
endtask

task automatic hdr_bt_chain(input bt_messages_t messages,input int unsigned cycle_budget,
    input time pattern_hold,output bt_message_results_t results,output bt_status_t status,
    input bit ccc_mode=0);
  bit entered,finished,acked;
  bt_status_t overall;
  bt_group_map_t planned;
  logic [7:0] group_opcode;
  octet_t planned_formats[address_t];
  bit broadcast_mlane_set;
  octet_t broadcast_format;
  results.delete(); status=BT_BAD_ARGUMENT; overall=BT_OK;
  if(!messages.size() || !cycle_budget || pattern_hold<32ns ||
     (shared_handoff && !controller_role_active)) return;
  group_opcode=ccc_mode?messages[0].header.command[7:0]:'x;
  planned=group_members;
  foreach(messages[i]) begin
    bt_message_t request;
    request=messages[i];
    if(!valid_hdr_bt_format(request.format) || request.format[7:3]!=messages[0].format[7:3] ||
       (request.header.ccc_continue && !ccc_mode) ||
       (request.header.target_clock && (!hdr_bt_resolved_clock || !hdr_bt_clock_timeout)) ||
       !(legal_da(request.header.address) || (ccc_mode && request.header.address==7'h7e)) ||
       !bt_valid_header(request.header,planned.exists(request.header.address))) return;
    if(request.header.read_en && request.header.address!=7'h7e) begin
      if(!request.max_read_bytes || request.max_read_bytes%2 || request.write_bytes.size() ||
         (!request.header.disallow_delay && !request.max_delay_bytes)) return;
    end else begin
      if(request.write_bytes.size()%2) return;
      foreach(request.write_bytes[j]) if($isunknown(request.write_bytes[j])) return;
    end
    if(hdr_bt_changes_groups(group_opcode,request)) begin
      if(group_opcode===8'h9b && (request.write_bytes.size()!=2 ||
         !legal_da(request.write_bytes[0][7:1]) || request.write_bytes[0][0] ||
         planned.exists(request.header.address))) return;
      apply_hdr_bt_group_change(planned,group_opcode,request);
    end else if(group_members.exists(request.header.address) &&
                !planned.exists(request.header.address)) return;
  end
  if(rst_n!==1) begin status=BT_RESET; return; end
  if(observed_scl!==1 || sda_in!==1) begin status=BT_BUS_BUSY; return; end
  fork begin
    fork
      begin
        const octet_t enter_bt=8'h23;
        status=BT_OK;
        planned=group_members;
        foreach(messages[i]) begin
          bit changes_groups,mlane_set,format_planned;
          address_t address;
          octet_t planned_format,requested_format;
          changes_groups=hdr_bt_changes_groups(group_opcode,messages[i]);
          address=messages[i].header.address;
          mlane_set=(group_opcode===MLANE_BCAST && i==0) ||
                    (group_opcode===MLANE_DIRECT && messages[i].header.ccc_continue &&
                     !messages[i].header.read_en);
          requested_format=messages[i].write_bytes.size()?messages[i].write_bytes[0]:8'h00;
          format_planned=planned_formats.exists(address) || broadcast_mlane_set;
          planned_format=planned_formats.exists(address)?planned_formats[address]:broadcast_format;
          if(changes_groups && group_opcode===8'h2c)
            check_hdr_bt_broadcast_group_reset(status);
          else if(address!=7'h7e) begin
            if(format_planned && messages[i].format!=planned_format) status=BT_BAD_ARGUMENT;
            else check_hdr_bt_capability(messages[i].header,messages[i].format,status,
                                         messages[i].header.ccc_continue,changes_groups,planned,
                                         !format_planned,mlane_set,
                                         mlane_set?requested_format:planned_format);
          end
          if(status!=BT_OK) break;
          if(changes_groups) apply_hdr_bt_group_change(planned,group_opcode,messages[i]);
          if(mlane_set) begin
            if(address==7'h7e) begin
              broadcast_format=requested_format;
              broadcast_mlane_set=1;
            end else planned_formats[address]=requested_format;
          end
        end
        if(status==BT_OK) begin
          retry_header(8'hfc,4,acked);
          if(!acked) status=BT_NACK;
          else begin
            for(int j=7;j>=0;j--) sdr(enter_bt[j],1);
            sdr(~^enter_bt,1);
            entered=1;
            foreach(messages[i]) begin
              bt_message_result_t result;
              if(i) hdr_bt_restart_bus(pattern_hold);
              execute_hdr_bt_message(messages[i],result);
              if(result.status==BT_NACK && messages[i].header.ccc_continue &&
                 messages[i].header.read_en && hdr_ccc_retries_get(group_opcode)) begin
                hdr_bt_restart_bus(pattern_hold);
                execute_hdr_bt_message(messages[i],result);
              end
              results.push_back(result);
              status=result.status;
              if(hdr_bt_changes_groups(group_opcode,messages[i])) begin
                if(status!=BT_OK) begin overall=status; break; end
                apply_hdr_bt_group_change(group_members,group_opcode,messages[i]);
              end
              if(status==BT_NACK && ccc_mode && messages[i].header.address==7'h7e) begin
                overall=BT_NACK; break;
              end
              if(status!=BT_OK && group_opcode===MLANE_DIRECT &&
                 messages[i].header.ccc_continue && !messages[i].header.read_en) begin
                overall=status; break;
              end
              if(status inside {BT_NACK,BT_TERMINATED,BT_READ_LIMIT}) begin
                if(overall==BT_OK) overall=status;
              end else if(status!=BT_OK) break;
            end
            if(status inside {BT_OK,BT_NACK,BT_TERMINATED,BT_READ_LIMIT}) status=overall;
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
  if(rst_n!==1) begin idle(); status=BT_RESET; return; end
  fork begin
    fork
      begin
        if(entered) hdr_bt_exit_bus(pattern_hold);
        else if(!finished) stop_bus();
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(rst_n!==1) begin idle(); status=BT_RESET; end
endtask

task automatic run_hdr_bt_message(input address_t address,input octet_t format,
    input logic [31:0] command,input bit crc32,read_en,allow_delay,input bt_bytes_t payload,
    input int unsigned max_bytes,cycle_budget,max_delay_bytes,input time exit_hold,
    output bt_bytes_t received,output int unsigned transferred,output bt_status_t status);
  bt_message_t message;
  bt_messages_t messages;
  bt_message_results_t results;
  message.header='0;
  message.header.address=address; message.header.command=command;
  message.header.crc32=crc32; message.header.read_en=read_en;
  message.header.disallow_delay=read_en && !allow_delay;
  message.format=format; message.write_bytes=payload;
  message.max_read_bytes=max_bytes; message.max_delay_bytes=max_delay_bytes;
  messages.push_back(message);
  hdr_bt_chain(messages,cycle_budget,exit_hold,results,status);
  received.delete(); transferred=0;
  if(status!=BT_RESET && results.size()) begin
    received=results[0].read_bytes; transferred=results[0].transferred;
  end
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

task automatic fetch_pending_read_hdr_bt(input pending_read_notice_t notice,
    input octet_t format,input logic [31:0] command,input bit crc32,
    input int unsigned expected_bytes,cycle_budget,input time exit_hold,
    output bt_bytes_t payload,output bt_status_t status);
  int unsigned wire_bytes;
  payload.delete();
  status=BT_BAD_ARGUMENT;
  if($isunknown({notice.source,command,expected_bytes}) || !is_pending_read_mdb(notice.mdb) ||
     !expected_bytes || expected_bytes>32'h7ffffffe) return;
  wire_bytes=expected_bytes+(expected_bytes%2);
  hdr_bt_read(notice.source,format,command,crc32,0,wire_bytes,cycle_budget,exit_hold,payload,status);
  if(status!=BT_OK) return;
  if(payload.size()!=wire_bytes ||
     (expected_bytes%2 && payload[wire_bytes-1]!==8'h00)) begin
    payload.delete();
    status=BT_FRAMING;
  end else if(expected_bytes%2) void'(payload.pop_back());
endtask

// Event, activity and transfer-limit commands share the CCC transport.
task automatic hdr_bt_ccc(input octet_t opcode,coding_format,input bt_ccc_endpoints_t endpoints,
    input bt_messages_t following,input int unsigned cycle_budget,input time pattern_hold,
    output bt_message_results_t results,output bt_status_t status,
    input bt_ccc_payloads_t ccc_payloads={},input bit [127:0] occupied_addresses='0,
    input octet_t defining_byte=0,subcommand=0);
  bt_message_t msg;
  bit [127:0] selected_targets;
  bit supplied_payload,mlane_command,mlane_set;
  bit read_endpoints[$];
  bt_messages_t wire_messages;
  results.delete(); status=BT_BAD_ARGUMENT;
  if(!bt_supports_ccc(opcode) || !bt_query_selector_supported(opcode,defining_byte) ||
     !valid_hdr_bt_format(coding_format) || !endpoints.size()) return;
  if(opcode inside {SETXTIME_BCAST,SETXTIME_DIRECT}) begin
    if(!valid_timing_subcommand(subcommand)) return;
  end else if(subcommand) return;
  if(!opcode[7] && (endpoints.size()!=1 || endpoints[0].address!=7'h7e)) return;
  mlane_command=opcode inside {MLANE_BCAST,MLANE_DIRECT};
  if(mlane_command) begin
    if(ccc_payloads.size() && ccc_payloads.size()!=endpoints.size()) return;
    foreach(endpoints[i]) begin
      int length,expected;
      bit read_en;
      length=ccc_payloads.size()?ccc_payloads[i].size():0;
      read_en=opcode==MLANE_DIRECT && defining_byte!=ML_RESET && !length;
      if(read_en) begin
        if(!mlane_get_selector(defining_byte)) return;
      end else begin
        mlane_set=1;
        expected=mlane_set_length(defining_byte,group_members.exists(endpoints[i].address));
        if(expected<0 || length!=expected ||
           (length && !valid_hdr_bt_format(ccc_payloads[i][0]))) return;
        // A change to the common header coding requires a new HDR session.
        if((length && ccc_payloads[i][0][7:3]!=coding_format[7:3]) ||
           (!length && coding_format[7:3]!=0)) begin
          if(following.size() || endpoints.size()>1) return;
        end
      end
      read_endpoints.push_back(read_en);
    end
  end else foreach(endpoints[i]) read_endpoints.push_back(bt_ccc_is_read(opcode));
  if(opcode==8'h9b) foreach(endpoints[i]) begin
    if(selected_targets[endpoints[i].address]) return;
    selected_targets[endpoints[i].address]=1;
  end
  supplied_payload=bt_ccc_has_event_mask(opcode) || bt_ccc_is_topology(opcode) ||
                   bt_ccc_has_endpoint_table(opcode) ||
                   opcode inside {8'h0a,8'h8a,8'h9b,SETBUSCON};
  if(supplied_payload) begin
    if(ccc_payloads.size()!=endpoints.size()) return;
    foreach(ccc_payloads[i]) begin
      if(bt_ccc_has_event_mask(opcode)) begin
        if(ccc_payloads[i].size()!=1 || !ccc_payloads[i][0] || (ccc_payloads[i][0]&8'hf4)) return;
      end else if(opcode===SETBUSCON) begin
        if(!ccc_payloads[i].size() || !valid_basic_bus_context(ccc_payloads[i][0])) return;
      end else if(bt_ccc_is_topology(opcode)) begin
        if(bt_topology_length(opcode,ccc_payloads[i],0)<0) return;
      end else if(bt_ccc_has_endpoint_table(opcode)) begin
        logic [31:0] words[$];
        bridge_targets_t bridges;
        routing_entries_t routes;
        if(bt_endpoint_table_length(ccc_payloads[i],0)<0) return;
        for(int j=0;j<ccc_payloads[i].size();j++) words.push_back({24'b0,ccc_payloads[i][j]});
        if(opcode==SETBRGTGT) begin
          if(!decode_bridge_targets(endpoints[i].address,words,bridges)) return;
          foreach(bridges[j])
            if(bridges[j].dynamic_addr && (group_members.exists(bridges[j].dynamic_addr) ||
                                         occupied_addresses[bridges[j].dynamic_addr])) return;
        end else begin
          if(!decode_routes(endpoints[i].address,words,routes)) return;
          foreach(routes[j])
            if(group_members.exists(routes[j].dynamic_addr) ||
               occupied_addresses[routes[j].dynamic_addr]) return;
        end
      end else if(opcode==8'h9b) begin
        address_t group_address;
        if(ccc_payloads[i].size()!=1 || $isunknown(ccc_payloads[i][0]) || ccc_payloads[i][0][0]) return;
        group_address=ccc_payloads[i][0][7:1];
        if(!legal_da(group_address) || selected_targets[group_address] ||
           (occupied_addresses[group_address] && !group_members.exists(group_address))) return;
        if(group_members.exists(group_address) && group_members[group_address][endpoints[i].address]) return;
      end else if(!(ccc_payloads[i].size() inside {2,3})) return;
      for(int j=0;j<ccc_payloads[i].size();j++) if($isunknown(ccc_payloads[i][j])) return;
    end
  end else if(!mlane_command && ccc_payloads.size()) return;
  if(opcode[7]) foreach(endpoints[i]) begin
    if(!legal_da(endpoints[i].address) || !valid_hdr_bt_format(endpoints[i].format) ||
       endpoints[i].format[7:3]!=coding_format[7:3] ||
       ((read_endpoints[i] || bt_ccc_has_endpoint_table(opcode) ||
         opcode==8'h9b) &&
        group_members.exists(endpoints[i].address))) return;
  end
  foreach(following[i])
    if(following[i].header.ccc_continue || following[i].header.address==7'h7e) return;
  if(opcode==SETXTIME_DIRECT) foreach(endpoints[i]) begin
    if(group_members.exists(endpoints[i].address)) begin
      bit supported;
      exchange_timing_group_supported(endpoints[i].address,subcommand,supported);
      if(!supported) begin status=BT_CAPABILITY; return; end
    end
  end
  msg.header='0;
  msg.header.address=7'h7e;
  msg.header.command={8'b0,(opcode==SETXTIME_BCAST?subcommand:8'b0),defining_byte,opcode};
  msg.format=common_hdr_bt_format(coding_format);
  if(opcode==8'h09) begin
    if($isunknown(endpoints[0].max_write_length) || !endpoints[0].max_write_length) return;
    msg.write_bytes={endpoints[0].max_write_length[15:8],endpoints[0].max_write_length[7:0]};
  end
  if(!opcode[7] && (supplied_payload || (mlane_set && ccc_payloads.size()))) begin
    msg.write_bytes=ccc_payloads[0];
    if(msg.write_bytes.size()%2) msg.write_bytes.push_back(8'h00);
  end
  wire_messages.push_back(msg);
  if(opcode[7]) begin
    foreach(endpoints[i]) begin
      msg.header='0;
      msg.header.address=endpoints[i].address; msg.header.ccc_continue=1;
      if(opcode==SETXTIME_DIRECT) msg.header.command[7:0]=subcommand;
      msg.format=endpoints[i].format; msg.write_bytes.delete();
      if(opcode==8'h89) begin
        if($isunknown(endpoints[i].max_write_length) || !endpoints[i].max_write_length) return;
        msg.write_bytes={endpoints[i].max_write_length[15:8],endpoints[i].max_write_length[7:0]};
      end
      if(supplied_payload || (mlane_command && ccc_payloads.size())) begin
        msg.write_bytes=ccc_payloads[i];
        if(msg.write_bytes.size()%2) msg.write_bytes.push_back(8'h00);
      end
      if(read_endpoints[i]) begin
        msg.header.read_en=1; msg.header.disallow_delay=1;
        msg.max_read_bytes=bt_ccc_wire_budget(opcode,defining_byte);
      end
      wire_messages.push_back(msg);
    end
    if(following.size()) begin
      msg.header='0; msg.header.address=7'h7e; msg.header.read_en=1; msg.header.disallow_delay=1;
      msg.format=common_hdr_bt_format(coding_format);
      msg.write_bytes.delete(); msg.max_read_bytes=0;
      wire_messages.push_back(msg);
    end
  end
  foreach(following[i]) wire_messages.push_back(following[i]);
  hdr_bt_chain(wire_messages,cycle_budget,pattern_hold,results,status,1);
  for(int i=1;i<results.size() && i<=endpoints.size();i++)
    if(read_endpoints[i-1] && results[i].status==BT_OK) begin
      int logical_length;
      logical_length=bt_ccc_logical_length(opcode,results[i].read_bytes.size(),defining_byte);
      if(logical_length<0 ||
         ((opcode inside {8'h8e,8'h8f,MLANE_DIRECT,RSTACT_DIRECT}) && logical_length<results[i].read_bytes.size() &&
          results[i].read_bytes[results[i].read_bytes.size()-1]!==0)) begin
        results[i].read_bytes.delete(); results[i].status=BT_FRAMING;
        if(status inside {BT_OK,BT_NACK,BT_TERMINATED,BT_READ_LIMIT}) status=BT_FRAMING;
      end else if(logical_length!=results[i].read_bytes.size())
        void'(results[i].read_bytes.pop_back());
    end
endtask

// GETPID is SDR-only. Read BCR and DCR in HDR-BT.
task automatic hdr_bt_identity(input address_t address,input octet_t format,
    input int unsigned cycle_budget_per_ccc,input time pattern_hold,
    output logic [63:0] identity,output bt_status_t status);
  bt_ccc_endpoints_t endpoints;
  bt_message_results_t results;
  logic [7:0] pid_bytes[$];
  int unsigned pid_status;
  logic [63:0] received_identity;
  identity='x;
  status=BT_BAD_ARGUMENT;
  if(!legal_da(address) || group_members.exists(address) || !valid_hdr_bt_format(format) ||
     !cycle_budget_per_ccc || pattern_hold<32ns || (shared_handoff && !controller_role_active)) return;
  if(rst_n!==1) begin status=BT_RESET; return; end
  ccc_read_bytes(8'h8d,address,6,6,pid_bytes,pid_status,0,0,1);
  case(pid_status)
    0: ;
    2,11: begin status=BT_NACK; return; end
    3: begin status=BT_BUS_BUSY; return; end
    default: begin status=BT_FRAMING; return; end
  endcase
  for(int i=0;i<6;i++) received_identity[63-8*i-:8]=pid_bytes[i];
  endpoints.push_back('{address,format,16'h0000});
  for(int opcode=8'h8e;opcode<=8'h8f;opcode++) begin
    hdr_bt_ccc(octet_t'(opcode),format,endpoints,{},cycle_budget_per_ccc,pattern_hold,results,status);
    if(status!=BT_OK) return;
    if(results.size()!=2 || results[1].read_bytes.size()!=1) begin
      status=BT_FRAMING;
      return;
    end
    case(opcode)
      8'h8e: received_identity[15:8]=results[1].read_bytes[0];
      8'h8f: received_identity[7:0]=results[1].read_bytes[0];
    endcase
  end
  identity=received_identity;
endtask

task automatic announce_hdr_bt_topology(input device_list_t devices,input group_list_t groups,
    input octet_t coding_format,input int unsigned cycle_budget,input time pattern_hold,
    output bt_message_results_t results,output bt_status_t status,input bit group_updates_only=0);
  topology_frames_t frames;
  bt_messages_t messages;
  results.delete(); status=BT_BAD_ARGUMENT;
  if(!valid_hdr_bt_format(coding_format) ||
     !build_topology_frames(devices,groups,group_updates_only,frames)) return;
  foreach(frames[i]) begin
    bt_message_t msg;
    msg.header='0;
    msg.header.address=7'h7e;
    msg.header.command={24'b0,frames[i].opcode};
    msg.format=common_hdr_bt_format(coding_format);
    foreach(frames[i].data[j]) msg.write_bytes.push_back(frames[i].data[j]);
    if(msg.write_bytes.size()%2) msg.write_bytes.push_back(0);
    messages.push_back(msg);
  end
  hdr_bt_chain(messages,cycle_budget,pattern_hold,results,status,1);
endtask
