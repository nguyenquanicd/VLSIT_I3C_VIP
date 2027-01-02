// SPDX-License-Identifier: Apache-2.0

function void track_hdr_bt_groups(transfer_t item);
  da_t address,new_group;
  if($isunknown(item.address)) return;
  address=item.address[6:0];
  tag_group(item,address);
  if(item.read_en && item.observed_ccc inside {8'h8e,8'h8f} &&
     item.observed_defining===0 && legal_dynamic(address))
    track_identity_readback(item,item.observed_ccc,address);
  if(item.hdr_bt_status!=BT_OK || item.read_en || item.rejected || item.malformed) return;
  case(item.observed_ccc)
    i3c_topology_pkg::DEFTGTS, i3c_topology_pkg::DEFGRPA: begin
      i3c_topology_pkg::payload_t bytes_q;
      bit accepted;
      if(address!=7'h7e) return;
      foreach(item.words[i]) bytes_q.push_back(item.words[i][7:0]);
      accepted=item.observed_ccc==i3c_topology_pkg::DEFTGTS ?
        advertised_topology.accept_targets(bytes_q) : advertised_topology.accept_group(bytes_q);
      if(!accepted) begin item.malformed=1; item.reason="Invalid topology announcement"; end
    end
    8'h9b: begin
      if(item.group_addressed || item.words.size()!=1 || $isunknown(item.words[0][7:0]) ||
         item.words[0][0]) return;
      new_group=item.words[0][7:1];
      if(!legal_dynamic(new_group) || new_group==address || bindings.exists(new_group)) begin
        item.address_conflict=1; return;
      end
      groups[new_group][address]=1;
      advertised_topology.membership_added(new_group);
      item.assigned_group=new_group;
    end
    8'h9c: if(!item.words.size()) begin
      advertised_topology.membership_reset(address);
      if(item.group_addressed) groups.delete(address);
      else forget_group_member(address);
    end
    8'h2c: if(address==7'h7e && !item.words.size()) begin
      groups.delete(); advertised_topology.clear();
    end
    default: ;
  endcase
endfunction

function automatic bt_status_t decode_hdr_bt_body(const ref bt_samples_t body,
    input bt_header_t hdr_header,input logic [7:0] opcode,selector,output bt_bytes_t bytes_q,
    output logic [7:0] selected_format,output bit terminated,output int unsigned delay_bytes);
  localparam logic [7:0] formats[6]='{8'h00,8'h01,8'h03,8'h19,8'h1b,8'h3b};
  bt_status_t outcome,last_error;
  int unsigned matches_found;
  bit crc_error,common_body;
  bytes_q.delete(); selected_format='x; terminated=0; delay_bytes=0;
  if(!body.size()) return BT_OK;
  common_body=hdr_header.address==7'h7e;
  matches_found=0;
  last_error=BT_FRAMING;
  foreach(formats[i]) begin
    bt_bytes_t decoded;
    bt_status_t status;
    int unsigned delays;
    bit was_terminated;
    if(formats[i][7:3]!=cfg.hdr_bt_bus_format[7:3] ||
       (common_body && formats[i]!=i3c_topology_pkg::common_hdr_bt_format(cfg.hdr_bt_bus_format))) continue;
    status=bt_decode_payload(hdr_header,formats[i],body,decoded,was_terminated,delays);
    if(status==BT_BAD_CRC) crc_error=1;
    last_error=status;
    if(status inside {BT_OK,BT_CRC_UNVERIFIED}) begin
      matches_found++;
      outcome=status; bytes_q=decoded; selected_format=formats[i]; terminated=was_terminated;
      delay_bytes=delays;
    end
  end
  if(matches_found==1) begin
    if(!$isunknown(opcode)) begin
      int logical_length;
      logical_length=(!hdr_header.read_en &&
                      opcode inside {i3c_topology_pkg::MLANE_BCAST,i3c_topology_pkg::MLANE_DIRECT}) ?
                     bt_mlane_set_payload_length(selector,bytes_q,0) :
                     bt_ccc_is_topology(opcode) ? bt_topology_length(opcode,bytes_q,1) :
                     bt_ccc_has_endpoint_table(opcode) ? bt_endpoint_table_length(bytes_q,1) :
                     bt_ccc_logical_length(opcode,bytes_q.size(),selector);
      if(logical_length<0 ||
         ((bt_ccc_is_topology(opcode) || bt_ccc_has_endpoint_table(opcode)) && terminated) ||
         ((opcode inside {8'h8e,8'h8f,i3c_topology_pkg::MLANE_DIRECT,i3c_topology_pkg::RSTACT_DIRECT}) &&
          logical_length<bytes_q.size() &&
          bytes_q[bytes_q.size()-1]!==0)) return BT_FRAMING;
      if(logical_length<bytes_q.size()) void'(bytes_q.pop_back());
    end
    return outcome;
  end
  bytes_q.delete(); selected_format='x; terminated=0; delay_bytes=0;
  if(matches_found>1) return BT_FRAMING;
  return crc_error?BT_BAD_CRC:last_error;
endfunction

function automatic void publish_hdr_bt_segment(const ref bt_samples_t captured,
    input bit overflow,input bit restart,input int unsigned ordinal,input time started_at,
    ref logic [7:0] direct_opcode,direct_defining);
  transfer_t item;
  bt_header_t hdr_header;
  bt_samples_t body;
  bt_bytes_t payload;
  bt_status_t status;
  int cursor;
  logic [7:0] opcode,defining_byte;
  if(!captured.size() && !overflow) return;
  item=begin_transfer("hdr_bt");
  item.hdr=1; item.hdr_bt=1; item.started=started_at;
  item.segment=ordinal; item.restarted=ordinal!=0; item.repeated_end=restart;
  cursor=0;
  status=bt_decode_header(captured,cursor,cfg.hdr_bt_bus_format,0,hdr_header);
  if(status inside {BT_OK,BT_NACK}) begin
    item.header={hdr_header.address,hdr_header.read_en};
    item.address={3'b0,hdr_header.address}; item.read_en=hdr_header.read_en;
    item.hdr_bt_command=hdr_header.command;
    item.hdr_bt_crc32=hdr_header.crc32; item.hdr_bt_target_clock=hdr_header.target_clock;
    item.header_ack=status==BT_OK;
    if(hdr_header.address==7'h7e) begin
      direct_opcode='x; direct_defining='x;
      if(hdr_header.ccc_continue) status=BT_FRAMING;
      else if(!hdr_header.read_en) begin
        opcode=hdr_header.command[7:0];
        defining_byte=hdr_header.command[15:8];
        if(i3c_topology_pkg::hdr_ccc_prohibited(opcode)) status=BT_FRAMING;
        else if(status==BT_OK && !overflow && opcode[7] && cursor==captured.size()) begin
          direct_opcode=opcode; direct_defining=defining_byte;
        end
      end
    end else if(hdr_header.ccc_continue) begin
      opcode=direct_opcode; defining_byte=direct_defining;
      if($isunknown(opcode) ||
         (bt_ccc_has_endpoint_table(opcode) &&
          (hdr_header.read_en || hdr_header.command!==0 || defining_byte!==0 ||
           hdr_header.address==7'h7e)) ||
         (opcode===i3c_topology_pkg::SETXTIME_DIRECT &&
          (hdr_header.read_en || hdr_header.command[31:8]!==0 ||
           !i3c_topology_pkg::valid_timing_subcommand(hdr_header.command[7:0]))) ||
         (opcode===i3c_topology_pkg::MLANE_DIRECT &&
          (hdr_header.command!==0 ||
           (hdr_header.read_en ? !i3c_topology_pkg::mlane_get_selector(defining_byte) :
            i3c_topology_pkg::mlane_set_length(defining_byte,groups.exists(hdr_header.address))<0))) ||
         (opcode===i3c_topology_pkg::RSTACT_DIRECT &&
          (!hdr_header.read_en || !bt_query_selector_supported(opcode,defining_byte)))) status=BT_FRAMING;
    end else if(!$isunknown(direct_opcode)) status=BT_FRAMING;
    item.observed_ccc=opcode; item.observed_defining=defining_byte;
    if(overflow) status=BT_TRUNCATED;
    else if(status==BT_NACK && cursor!=captured.size()) status=BT_FRAMING;
    if(status==BT_OK) begin
      for(int i=cursor;i<captured.size();i++) body.push_back(captured[i]);
      if((hdr_header.read_en && !body.size()) ||
         (!hdr_header.read_en &&
          (opcode===i3c_topology_pkg::MLANE_BCAST ||
           (opcode===i3c_topology_pkg::MLANE_DIRECT && hdr_header.ccc_continue)) &&
          (i3c_topology_pkg::mlane_set_length(defining_byte,groups.exists(hdr_header.address))<0 ||
           ((defining_byte===i3c_topology_pkg::ML_HDR_BT) != (body.size()!=0)))) ||
         (hdr_header.address==7'h7e && !$isunknown(opcode) && opcode[7] && body.size()) ||
         ((opcode inside {8'h2c,8'h9c,i3c_topology_pkg::SETXTIME_BCAST,
                           i3c_topology_pkg::SETXTIME_DIRECT}) && body.size()) ||
         (opcode===i3c_topology_pkg::SETXTIME_BCAST &&
          (hdr_header.command[31:24]!==0 || defining_byte!==0 ||
           !i3c_topology_pkg::valid_timing_subcommand(hdr_header.command[23:16]))) ||
         ((opcode inside {8'h9b,i3c_topology_pkg::SETBUSCON} || bt_ccc_is_topology(opcode) ||
           bt_ccc_has_endpoint_table(opcode)) &&
          !body.size())) status=BT_FRAMING;
      else begin
        bit terminated;
        status=decode_hdr_bt_body(body,hdr_header,opcode,defining_byte,payload,
                                  item.hdr_bt_format,terminated,item.hdr_bt_delay_bytes);
        item.terminated=terminated;
        item.has_crc=body.size()!=0 && (status inside {BT_OK,BT_CRC_UNVERIFIED,BT_BAD_CRC});
        foreach(payload[i]) item.words.push_back({24'b0,payload[i]});
      end
    end
  end
  if(overflow) status=BT_TRUNCATED;
  item.hdr_bt_status=status;
  item.rejected=status==BT_NACK;
  item.malformed=!(status inside {BT_OK,BT_NACK,BT_CRC_UNVERIFIED});
  if(item.malformed) item.reason=status.name();
  if(cfg.track_addresses && (overflow ||
     ((item.malformed || status==BT_CRC_UNVERIFIED) &&
     ($isunknown(item.header) || (opcode inside {8'h2c,8'h9b,8'h9c}))))) begin
    groups.delete(); advertised_topology.clear();
  end
  publish(item);
endfunction

protected longint unsigned hdr_bt_edge_cycle;

task automatic observe_hdr_bt_session();
  bt_samples_t captured;
  logic old_scl,old_sda;
  logic [7:0] direct_opcode,direct_defining;
  realtime last_transition;
  time hdr_started;
  int unsigned falls,ordinal;
  bit restart_suffix,skip_restart_fall,overflow;
  old_scl=cfg.vif.observed_scl; old_sda=cfg.vif.sda_in;
  last_transition=$realtime; hdr_bt_edge_cycle=cycle_count;
  forever begin
    logic scl,sda;
    @(cfg.vif.observed_scl or cfg.vif.sda_in);
    scl=cfg.vif.observed_scl; sda=cfg.vif.sda_in; hdr_bt_edge_cycle=cycle_count;
    if(scl!==old_scl) begin
      if(scl===1 && old_scl===0 && restart_suffix && $realtime-last_transition>=32ns) begin
        publish_hdr_bt_segment(captured,overflow,1,ordinal,hdr_started,direct_opcode,direct_defining);
        captured.delete(); overflow=0; ordinal++; skip_restart_fall=1;
      end else if(scl===0 && skip_restart_fall) skip_restart_fall=0;
      else if(!$isunknown({scl,old_scl}) && !overflow) begin
        if(!captured.size()) hdr_started=$time;
        if(captured.size()<cfg.hdr_bt_max_edges)
          captured.push_back({cfg.vif.hdr_bt_sda_in,sda});
        else overflow=1;
      end else if($isunknown({scl,old_scl})) overflow=1;
      falls=0; restart_suffix=0;
    end else if(sda!==old_sda && scl===0) begin
      if($realtime-last_transition<32ns || $isunknown({sda,old_sda})) begin
        falls=0; restart_suffix=0;
      end else if(sda===0) begin
        falls++; restart_suffix=0;
        if(falls==4) begin
          publish_hdr_bt_segment(captured,overflow,0,ordinal,hdr_started,direct_opcode,direct_defining);
          return;
        end
      end else restart_suffix=falls==2;
    end
    old_scl=scl; old_sda=sda; last_transition=$realtime;
  end
endtask

task automatic wait_hdr_bt_exit_only();
  int unsigned falls;
  forever begin
    @(negedge cfg.vif.sda_in or posedge cfg.vif.observed_scl);
    if(cfg.vif.observed_scl===1) falls=0;
    else if(cfg.vif.observed_scl===0 && cfg.vif.sda_in===0) begin
      falls++;
      if(falls==4) return;
    end
  end
endtask

task automatic wait_hdr_bt_timeout();
  if(!cfg.decode_limit) wait(1'b0);
  do @(cfg.vif.mon); while(cycle_count-hdr_bt_edge_cycle<cfg.decode_limit);
endtask

task automatic watch_hdr_bt();
  forever begin
    bit observed_exit,timed_out;
    wait(bt_mode && cfg.vif.rst_n===1);
    fork begin
      fork
        begin observe_hdr_bt_session(); observed_exit=1; end
        wait(!bt_mode || cfg.vif.rst_n!==1);
        begin wait_hdr_bt_timeout(); timed_out=1; end
      join_any
      disable fork;
    end join
    if(timed_out && bt_mode && cfg.vif.rst_n===1) begin
      transfer_t item;
      item=begin_transfer("hdr_bt_timeout");
      item.hdr=1; item.hdr_bt=1; item.hdr_bt_status=BT_TRUNCATED;
      item.malformed=1; item.reason="HDR-BT idle timeout";
      if(cfg.track_addresses) begin groups.delete(); advertised_topology.clear(); end
      publish(item);
      // Stay out of the SDR decoder until Exit or reset restores framing.
    end
    if(observed_exit && bt_mode && cfg.vif.rst_n===1) begin
      pending_ccc='x; pending_defining='x;
      flush_frame_decoder(); last_scl=0; last_sda=0;
    end else if(timed_out && bt_mode && cfg.vif.rst_n===1) begin
      // Resume the boundary detector with unreadable payload state.
      fork begin
        fork
          begin
            wait_hdr_bt_exit_only();
            if(bt_mode && cfg.vif.rst_n===1) begin
              flush_frame_decoder(); last_scl=0; last_sda=0;
            end
          end
          wait(!bt_mode || cfg.vif.rst_n!==1);
        join_any
        disable fork;
      end join
    end else wait(!bt_mode);
  end
endtask
