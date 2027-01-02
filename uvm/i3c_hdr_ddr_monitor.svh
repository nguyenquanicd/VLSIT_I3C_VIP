// SPDX-License-Identifier: Apache-2.0

function void track_hdr_ddr_ccc(transfer_t item);
  da_t address,new_group;
  logic [7:0] payload[$];
  if($isunknown(item.address)) return;
  address=item.address[6:0];
  tag_group(item,address);
  if(item.hdr_ddr_phase==i3c_topology_pkg::DDR_CCC_SELECTOR && bindings.exists(address)) begin
    item.target_identity=bindings[address].identity;
    item.address_conflict=bindings[address].conflict || item.group_addressed;
    item.identity_confirmed=bindings[address].confirmed && !item.address_conflict;
  end
  if(item.read_en) begin
    if(!item.group_addressed && item.observed_defining===0 && legal_dynamic(address) &&
       item.observed_ccc inside {8'h8e,8'h8f})
      track_identity_readback(item,item.observed_ccc,address);
    return;
  end
  if(item.observed_defining===0) case(item.observed_ccc)
    i3c_topology_pkg::DEFTGTS,i3c_topology_pkg::DEFGRPA: begin
      i3c_topology_pkg::payload_t bytes_q;
      int length;
      bit ok;
      if(address!=7'h7e || !item.get_hdr_ddr_ccc_payload(payload)) return;
      length=bt_topology_length(item.observed_ccc,payload,1);
      for(int i=0;i<length;i++) bytes_q.push_back(payload[i]);
      if(length>=0) begin
        if(item.observed_ccc==i3c_topology_pkg::DEFTGTS)
          ok=advertised_topology.accept_targets(bytes_q);
        else ok=advertised_topology.accept_group(bytes_q);
      end
      if(!ok) begin item.malformed=1; item.reason="Invalid topology announcement"; end
    end
    8'h9b: if(!item.group_addressed && item.get_hdr_ddr_ccc_payload(payload,1) &&
              !$isunknown(payload[0]) && !payload[0][0]) begin
      new_group=payload[0][7:1];
      if(!legal_dynamic(new_group) || new_group==address || bindings.exists(new_group))
        item.address_conflict=1;
      else begin
        groups[new_group][address]=1;
        advertised_topology.membership_added(new_group);
        item.assigned_group=new_group;
      end
    end
    8'h9c: if(item.get_hdr_ddr_ccc_payload(payload,0)) begin
      advertised_topology.membership_reset(address);
      if(item.group_addressed) groups.delete(address);
      else forget_group_member(address);
    end
    8'h2c: if(address==7'h7e && item.get_hdr_ddr_ccc_payload(payload,0)) begin
      groups.delete();
      advertised_topology.clear();
    end
    default: ;
  endcase
  if(item.observed_defining inside {0,1,2} && item.get_hdr_ddr_ccc_payload(payload,0)) begin
    if(item.observed_ccc===8'h2a && address==7'h7e) begin
      broadcast_reset=item.observed_defining;
      reset_by_address.delete();
    end else if(item.observed_ccc===8'h9a && !item.group_addressed)
      reset_by_address[address]=item.observed_defining;
  end
endfunction

function void ddr_framing_error(string reason);
  if(!frame.malformed) frame.reason=reason;
  frame.malformed=1;
endfunction

function void consume_ddr_symbol(logic [17:0] body);
  logic feedback;
  if($isunknown(body) || body[1:0]!=={^(body[17:2]&16'haaaa),~^(body[17:2]&16'h5555)})
    ddr_framing_error("HDR-DDR parity");
  for(int k=17;k>=2;k--) begin
    feedback=running_crc[4]^body[k];
    running_crc={running_crc[3:0],1'b0}^(feedback?5'h05:5'h00);
  end
endfunction

function void start_ddr_frame(int unsigned ordinal);
  frame=begin_transfer("hdr_ddr");
  frame.hdr=1;
  frame.restarted=ordinal!=0;
  frame.segment=ordinal;
  symbol_bits=0;
  octets=0;
  symbol='x;
endfunction

function void finish_ddr_frame(bit restart);
  frame.repeated_end=restart;
  if(!frame.has_crc && !((frame.terminated || frame.rejected) && symbol_bits==2))
    ddr_framing_error("Incomplete HDR-DDR segment");
  if(frame.hdr_ddr_phase==i3c_topology_pkg::DDR_CCC_INDICATOR) begin
    bit previous_ccc;
    previous_ccc=ddr_ccc_mode;
    ddr_ccc_mode=1;
    ddr_direct_valid=0;
    if(frame.words.size()) begin
      frame.observed_ccc=frame.words[0][15:8];
      frame.observed_defining=frame.words[0][7:0];
      if(i3c_topology_pkg::hdr_ccc_prohibited(frame.observed_ccc))
        ddr_framing_error("CCC prohibited in HDR mode");
      else if(frame.observed_ccc===8'h1f) begin
        frame.hdr_ddr_phase=i3c_topology_pkg::DDR_CCC_END;
        if(!previous_ccc || frame.words.size()!=1 || frame.observed_defining!==0)
          ddr_framing_error("Invalid HDR-DDR CCC end marker");
        if(!frame.malformed && frame.has_crc && !frame.terminated) ddr_ccc_mode=0;
      end else if(frame.observed_ccc[7]===1'b1) begin
        if(frame.words.size()!=1) ddr_framing_error("Unexpected Direct CCC Indicator data");
        if(!frame.malformed && frame.has_crc && !frame.terminated) begin
          ddr_direct_valid=1;
          ddr_ccc_opcode=frame.observed_ccc;
          ddr_ccc_selector=frame.observed_defining;
        end
      end
    end else if(!frame.rejected) ddr_framing_error("Missing HDR-DDR CCC command word");
  end
  if(!frame.malformed && !frame.terminated && frame.has_crc &&
     frame.observed_ccc inside {i3c_topology_pkg::MLANE_BCAST,i3c_topology_pkg::MLANE_DIRECT} &&
     !(frame.hdr_ddr_phase==i3c_topology_pkg::DDR_CCC_INDICATOR && frame.observed_ccc[7])) begin
    logic [7:0] bytes_q[$];
    int length;
    if(frame.read_en) begin
      if(!frame.get_hdr_ddr_ccc_payload(bytes_q))
        ddr_framing_error("Invalid HDR-DDR MLANE query payload");
      length=bt_ccc_logical_length(frame.observed_ccc,bytes_q.size(),frame.observed_defining);
    end else length=i3c_topology_pkg::mlane_set_length(frame.observed_defining,0);
    if(length<0 || !frame.get_hdr_ddr_ccc_payload(bytes_q,length))
      ddr_framing_error("Invalid HDR-DDR MLANE payload length or padding");
    else if(frame.observed_defining===i3c_topology_pkg::ML_HDR_BT && bytes_q.size()==1 &&
            !i3c_topology_pkg::valid_hdr_bt_format(bytes_q[0]))
      ddr_framing_error("Invalid HDR-DDR MLANE format byte");
  end
  publish(frame);
  frame=null;
endfunction

function void decode_ddr_clock(logic sda);
  if(frame.has_crc || frame.rejected) begin
    ddr_framing_error("Unexpected clock after HDR-DDR segment");
    return;
  end
  symbol[19-symbol_bits]=sda;
  symbol_bits++;
  if(!octets) begin
    if(symbol_bits==20) begin
      frame.command=symbol[17:2];
      frame.address=symbol[9:3];
      frame.read_en=symbol[17];
      frame.header={symbol[9:3],symbol[17]};
      frame.preambles.push_back(symbol[19:18]);
      frame.parity.push_back(symbol[1:0]);
      if(symbol[19:18]!==2'b01) ddr_framing_error("HDR-DDR command preamble");
      if(frame.header===8'hfc) frame.hdr_ddr_phase=i3c_topology_pkg::DDR_CCC_INDICATOR;
      else if(ddr_ccc_mode) begin
        frame.hdr_ddr_phase=i3c_topology_pkg::DDR_CCC_SELECTOR;
        if(ddr_direct_valid) begin
          frame.observed_ccc=ddr_ccc_opcode;
          frame.observed_defining=ddr_ccc_selector;
        end else ddr_framing_error("HDR-DDR Selector without a valid Direct CCC Indicator");
      end
      if(frame.hdr_ddr_phase!=i3c_topology_pkg::DDR_PRIVATE && symbol[0]!==1'b1)
        ddr_framing_error("HDR-DDR CCC acknowledgement parity bit");
      running_crc=31;
      consume_ddr_symbol(symbol[17:0]);
      octets=1;
      symbol_bits=0;
    end
    return;
  end
  if(symbol_bits==2) begin
    frame.preambles.push_back(symbol[19:18]);
    if(octets==1) begin
      case(symbol[19:18])
        2'b10: frame.header_ack=1;
        2'b11: begin frame.header_ack=0; frame.rejected=1; end
        default: ddr_framing_error("HDR-DDR first data preamble");
      endcase
    end else case(symbol[19:18])
      2'b10: frame.terminated=1;
      2'b01,2'b11: ;
      default: ddr_framing_error("HDR-DDR data or CRC preamble");
    endcase
  end
  if(symbol_bits==12 && (symbol[19:18]===2'b01 || frame.terminated)) begin
    frame.has_crc=1;
    frame.token=symbol[17:14];
    frame.crc=symbol[13:9];
    if(symbol[17:8]!=={4'hc,running_crc,1'b1})
      ddr_framing_error("HDR-DDR CRC trailer");
    return;
  end
  if(symbol_bits==20) begin
    consume_ddr_symbol(symbol[17:0]);
    frame.words.push_back(symbol[17:2]);
    frame.parity.push_back(symbol[1:0]);
    octets++;
    symbol_bits=0;
  end
endfunction

function void decode_ddr_pins(logic scl,sda);
  bit clock_change,restart,exit_seen;
  if(frame==null || (scl===last_scl && sda===last_sda)) return;
  clock_change=scl!==last_scl;
  if(clock_change) begin
    restart=scl===1'b1 && last_scl===1'b0 && exit_drops==2 && last_sda===1'b1 &&
            $realtime-ddr_last_transition>=cfg.hdr_ddr_boundary_min_hold;
    exit_drops=0;
  end else if(scl===1'b0) begin
    if($isunknown({last_sda,sda}) || $realtime-ddr_last_transition<cfg.hdr_ddr_boundary_min_hold)
      exit_drops=0;
    else if(sda===1'b0) begin
      exit_drops++;
      exit_seen=exit_drops==4;
    end
  end
  last_scl=scl;
  last_sda=sda;
  ddr_last_transition=$realtime;
  if(exit_seen) begin
    finish_ddr_frame(0);
    pending_ccc='x;
    pending_defining='x;
    clear_reset_selection();
    flush_frame_decoder();
    last_scl=0;
    last_sda=0;
  end else if(restart) begin
    int unsigned ordinal;
    ordinal=frame.segment+1;
    finish_ddr_frame(1);
    start_ddr_frame(ordinal);
    ddr_restart_pulse=1;
  end else if(clock_change) begin
    if($isunknown(scl)) ddr_framing_error("Unknown HDR-DDR clock");
    else if(ddr_restart_pulse) begin
      if(scl===1'b0) ddr_restart_pulse=0;
    end else decode_ddr_clock(sda);
  end
endfunction

// After ENTHDR0 is decoded by the SDR sampler, observe both edges directly.
task automatic watch_hdr_ddr();
  forever begin
    wait(ddr_mode && cfg.vif.rst_n===1);
    while(ddr_mode && cfg.vif.rst_n===1) begin
      decode_ddr_pins(cfg.vif.observed_scl,cfg.vif.sda_in);
      if(ddr_mode)
        @(cfg.vif.observed_scl or cfg.vif.sda_in or negedge ddr_mode or negedge cfg.vif.rst_n);
    end
  end
endtask
