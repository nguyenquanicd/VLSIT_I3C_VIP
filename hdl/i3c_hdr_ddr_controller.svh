// SPDX-License-Identifier: Apache-2.0

task automatic hdr_ddr_restart(input int unsigned hold_ticks);
  scl=0;
  sda_out=1;
  sda_oe=1;
  repeat(hold_ticks) tick();
  repeat(2) begin
    sda_out=0; repeat(hold_ticks) tick();
    sda_out=1; repeat(hold_ticks) tick();
  end
  scl=1; repeat(hold_ticks) tick();
  scl=0; repeat(hold_ticks) tick();
endtask

// The caller supplies the logical CCC payload; CRC covers the padded wire words.
task automatic hdr_ddr_ccc_segment(input address_t address,input bit read_en,
    input payload_t outgoing,input int unsigned read_bytes,
    output payload_t incoming,output int unsigned status);
  bit [15:0] words[$];
  bit early_end,crc_after_stop;
  int unsigned transferred,requested_words;
  incoming.delete();
  if(active_endxfer.exists(address)) begin
    early_end=!active_endxfer[address][5];
    crc_after_stop=active_endxfer[address][7:6]==2'b01;
  end else if(!read_en && group_members.exists(address)) begin
    bit settings_seen;
    for(int i=0;i<128;i++) if(group_members[address][i]) begin
      bit member_early,member_crc;
      if(active_endxfer.exists(i[6:0])) begin
        member_early=!active_endxfer[i[6:0]][5];
        member_crc=member_early && active_endxfer[i[6:0]][7:6]==2'b01;
      end
      if(settings_seen && {member_early,member_crc}!={early_end,crc_after_stop}) begin
        status=8;
        return;
      end
      early_end=member_early;
      crc_after_stop=member_crc;
      settings_seen=1;
    end
  end
  if(!read_en) begin
    for(int i=0;i<outgoing.size();i+=2)
      words.push_back({outgoing[i],i+1<outgoing.size()?outgoing[i+1]:8'h00});
    if(!words.size()) words.push_back(16'h0000);
  end
  requested_words=read_bytes/2+(read_bytes%2);
  flow_ddr_words({read_en,7'b0},address,1,early_end,crc_after_stop,
                 requested_words,words,transferred,status,1);
  if(status || !read_en) return;
  if(transferred!=requested_words || (read_bytes%2 && words[$][7:0]!=0)) begin
    status=1;
    return;
  end
  foreach(words[i]) begin
    incoming.push_back(words[i][15:8]);
    if(incoming.size()<read_bytes) incoming.push_back(words[i][7:0]);
  end
endtask

// CCCs share one HDR session. A selector NACK is local to its endpoint.
task automatic hdr_ddr_ccc_chain(input ddr_ccc_t commands[$],
    input bit end_with_marker,input ddr_private_t following[$],
    input int unsigned restart_ticks,output ddr_ccc_result_t results[$],
    output int unsigned status);
  const address_t broadcast=7'h7e;
  bit ack,fatal_error;
  ddr_ccc_result_t result;
  payload_t header;
  results.delete();
  status=4;
  if(!commands.size() || !restart_ticks || !ddr_setup_ticks || !ddr_hold_ticks ||
     (!end_with_marker && following.size())) return;
  foreach(commands[i]) begin
    if(commands[i].opcode==8'h1f || hdr_ccc_prohibited(commands[i].opcode)) return;
    if(commands[i].opcode[7]) begin
      if(!commands[i].endpoints.size() || commands[i].broadcast_data.size()) return;
    end else if(commands[i].endpoints.size()) return;
    if(commands[i].opcode==MLANE_BCAST) begin
      int bytes;
      bytes=mlane_set_length(commands[i].defining_byte,0);
      if(bytes<0 || commands[i].broadcast_data.size()!=bytes ||
         (bytes && !valid_hdr_bt_format(commands[i].broadcast_data[0]))) return;
    end
    for(int j=0;j<commands[i].endpoints.size();j++) begin
      ddr_ccc_endpoint_t endpoint;
      endpoint=commands[i].endpoints[j];
      if(!legal_da(commands[i].endpoints[j].address)) return;
      if(commands[i].endpoints[j].read_en) begin
        if(!commands[i].endpoints[j].read_bytes || commands[i].endpoints[j].data.size() ||
           group_members.exists(commands[i].endpoints[j].address)) return;
      end else if(commands[i].endpoints[j].read_bytes) return;
      if(commands[i].opcode==MLANE_DIRECT) begin
        if(endpoint.read_en) begin
          if(!mlane_get_selector(commands[i].defining_byte)) return;
        end else begin
          int bytes;
          bytes=mlane_set_length(commands[i].defining_byte,group_members.exists(endpoint.address));
          if(bytes<0 || endpoint.data.size()!=bytes || (bytes && !valid_hdr_bt_format(endpoint.data[0])))
            return;
        end
      end
    end
  end
  foreach(following[i]) begin
    if(!legal_da(following[i].address)) return;
    if(following[i].opcode[7]) begin
      if(!following[i].max_read_words || group_members.exists(following[i].address)) return;
    end else if(!following[i].words.size()) return;
  end

  enter_hdr_ddr(ack);
  if(!ack) return;
  status=0;
  foreach(commands[i]) begin
    if(i) hdr_ddr_restart(restart_ticks);
    header={commands[i].opcode,commands[i].defining_byte};
    for(int j=0;j<commands[i].broadcast_data.size();j++) header.push_back(commands[i].broadcast_data[j]);
    result.phase=DDR_CCC_INDICATOR;
    result.address=broadcast;
    result.opcode=commands[i].opcode;
    result.read_en=0;
    hdr_ddr_ccc_segment(broadcast,0,header,0,result.data,result.status);
    results.push_back(result);
    if(result.status) begin
      status=result.status;
      fatal_error=1;
      break;
    end
    for(int j=0;j<commands[i].endpoints.size();j++) begin
      ddr_ccc_endpoint_t endpoint;
      endpoint=commands[i].endpoints[j];
      hdr_ddr_restart(restart_ticks);
      result.phase=DDR_CCC_SELECTOR;
      result.address=endpoint.address;
      result.read_en=endpoint.read_en;
      hdr_ddr_ccc_segment(endpoint.address,endpoint.read_en,endpoint.data,
                          endpoint.read_bytes,result.data,result.status);
      results.push_back(result);
      if(result.status==6 && endpoint.read_en && hdr_ccc_retries_get(result.opcode)) begin
        hdr_ddr_restart(restart_ticks);
        hdr_ddr_ccc_segment(endpoint.address,1,endpoint.data,
                            endpoint.read_bytes,result.data,result.status);
        results.push_back(result);
      end
      if(result.status==6) status=6;
      else if(result.status) begin
        status=result.status;
        fatal_error=1;
        break;
      end
    end
    if(fatal_error) break;
  end
  if(!fatal_error && end_with_marker) begin
    hdr_ddr_restart(restart_ticks);
    header={8'h1f,8'h00};
    result.phase=DDR_CCC_END;
    result.address=broadcast;
    result.opcode=8'h1f;
    result.read_en=0;
    hdr_ddr_ccc_segment(broadcast,0,header,0,result.data,result.status);
    results.push_back(result);
    if(result.status) begin
      status=result.status;
      fatal_error=1;
    end
  end
  if(!fatal_error) foreach(following[i]) begin
    bit [15:0] words[$];
    int unsigned transferred;
    words=following[i].words;
    hdr_ddr_restart(restart_ticks);
    result.phase=DDR_PRIVATE;
    result.address=following[i].address;
    result.opcode=following[i].opcode;
    result.read_en=following[i].opcode[7];
    result.data.delete();
    flow_ddr_words(result.opcode,result.address,following[i].write_ack,
                   following[i].early_write_end,following[i].crc_after_stop,
                   following[i].max_read_words,words,transferred,result.status);
    if(result.read_en && !result.status) foreach(words[j]) begin
      result.data.push_back(words[j][15:8]);
      result.data.push_back(words[j][7:0]);
    end
    results.push_back(result);
    if(result.status) begin
      status=result.status;
      if(status!=6) break;
    end
  end
  hdr_exit();
endtask
