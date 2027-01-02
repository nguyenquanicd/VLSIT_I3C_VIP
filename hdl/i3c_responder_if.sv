// SPDX-License-Identifier: Apache-2.0
package i3c_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
    longint unsigned ticket;
    int unsigned epoch;
    bit needs_reply;
    bit [63:0] address;
    bit [31:0] id,meta,code;
    bit write;
    int unsigned delay_cycles=0;
    int unsigned count;
    i3c_hdr_bt_pkg::bt_block_delays_t hdr_bt_block_delays;
    logic [31:0] data[$],mask[$],side[$];
    i3c_topology_pkg::sdr_target_error_t sdr_error=i3c_topology_pkg::SDR_ERROR_NONE;
    i3c_topology_pkg::sdr_recovery_t sdr_recovery=i3c_topology_pkg::SDR_RECOVERY_NONE;
    function logic [31:0] word(int unsigned i);
      return i<data.size()?data[i]:0;
    endfunction
    function logic [31:0] strobe(int unsigned i);
      return i<mask.size()?mask[i]:'1;
    endfunction
    function logic [31:0] aux(int unsigned i);
      return i<side.size()?side[i]:0;
    endfunction
  endclass
endpackage

interface i3c_responder_if  (
  input logic clk,rst_n,
  input logic scl,sda,output logic sda_out,sda_oe
);
  timeunit 1ns; timeprecision 1ps;
  import i3c_responder_pkg::*;
  import i3c_topology_pkg::*;
  import i3c_hdr_bt_pkg::*;
  wire [3:1] hdr_bt_sda_in;
  logic [3:1] hdr_bt_sda_out,hdr_bt_sda_oe=0;
  bit hdr_bt_enable,hdr_bt_crc32_enable,hdr_bt_ccc_enable;
  time hdr_bt_response_delay=2ps;
  bit hdr_bt_target_clock_enable;
  logic hdr_bt_scl_out,hdr_bt_scl_oe=0;
  time hdr_bt_half_period=10ns,hdr_bt_first_fall_delay=20ns;
  int unsigned hdr_bt_max_bytes=4096;
  int unsigned hdr_bt_write_block_limit='1;
  bit capture_topology;
  topology advertised_topology=new();

  mailbox #(packet) requests=new();
  mailbox #(packet) replies=new();
  bit blocking_reply=0;
  bit running=0;
  typedef bit [63:0] policy_key_t;
  packet by_key[policy_key_t][$];
  function automatic void post_key(input policy_key_t k,input packet response);
    packet snapshot;
    if(response==null) $fatal(1,"Null response policy");
    snapshot=new response;
    by_key[k].push_back(snapshot);
  endfunction
  function automatic bit take_key(input policy_key_t k,output packet response);
    if(!by_key.exists(k)) return 0;
    response=by_key[k].pop_front();
    if(!by_key[k].size()) by_key.delete(k);
    return 1;
  endfunction
  bit flush_on_reset=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

function automatic bit legal_da(input bit [6:0] a);
  return a>=8 && a<120 && !(a inside {7'h3e,7'h5e,7'h6e,7'h76});
endfunction
  bit [6:0] static_addr;
  bit setaasa_enable=0;
  bit [47:0] pid;
  bit [7:0] bcr,dcr,ccc;
  bit vendor_test_enable,test_pattern_enable,vendor_test_active;
  bit [31:0] vendor_test_pid;
  bit daa_pid_valid;
  bit [47:0] daa_pid;
  bit bridge_enable;
  bit virtual_detect_enable,virtual_detect_flag;
  bridge_targets_t bridge_targets;
  logic [15:0] bridge_endpoint_id[address_t];
  bit routing_enable;
  bit [255:0] supported_route_ids;
  int unsigned route_result_depth=16,route_max_bytes=4096;
  int unsigned route_revision=0;
  routing_entries_t configured_routes;
  octet_t route_by_address[address_t],route_counter[octet_t];
  packet route_read_results[octet_t][$];

  function automatic void clear_bridge_targets();
    bridge_targets.delete();
    bridge_endpoint_id.delete();
  endfunction

  function automatic bit snapshot_bridge_targets(output bridge_targets_t targets);
    targets=bridge_targets;
    return bridge_enable;
  endfunction

  function automatic bit allow_route(input logic [7:0] route_id);
    if(running || $isunknown(route_id)) return 0;
    supported_route_ids[route_id]=1;
    return 1;
  endfunction

  function automatic void clear_routes();
    configured_routes.delete();
    route_by_address.delete();
    route_counter.delete();
    route_read_results.delete();
    route_revision++;
  endfunction

  function automatic int unsigned snapshot_routes(output routing_entries_t routes);
    routes=configured_routes;
    return route_revision;
  endfunction

  function automatic bit queue_route_read_result(input logic [7:0] route_id,
      input int unsigned revision,input logic [7:0] transaction_count,input logic [31:0] data[$]);
    packet response;
    if(rst_n!==1 || !routing_enable || revision!==route_revision ||
       $isunknown({route_id,transaction_count}) || !route_counter.exists(route_id) ||
       !data.size() || data.size()>route_max_bytes) return 0;
    if(route_read_results.exists(route_id) &&
       route_read_results[route_id].size()>=route_result_depth) return 0;
    if(!route_result_depth) return 0;
    foreach(data[i]) if($isunknown(data[i]) || data[i]>255) return 0;
    response=new();
    response.id=32'(transaction_count);
    response.data=data;
    route_read_results[route_id].push_back(response);
    return 1;
  endfunction

  bit getstatus_enable,getstatus_format1,status_protocol_error;
  bit [7:0] status_vendor;
  bit [1:0] status_activity;
  bit [3:0] status_pending_irq=1;
  bit length_limits_enable;
  bit target_reset_enable,whole_target_reset_supported=1;
  bit timing_control_enable,timing_mode0_enabled,timing_counter_overflow;
  octet_t timing_frequency,timing_inaccuracy;
  int unsigned timing_mode_epoch;
  bit timing_count_calibration=1;
  real timing_actual_hz=0.0; // Zero selects the GETXTIME nominal frequency.

  function automatic void apply_exchange_timing(input logic [7:0] subcommand);
    if(subcommand===TIMING_EXIT) timing_mode_epoch++;
    timing_mode0_enabled=subcommand===TIMING_MODE0;
  endfunction

  function automatic packet timing_response();
    packet reply;
    reply=new();
    reply.data.push_back(8'h02);
    reply.data.push_back({timing_counter_overflow,5'b0,timing_mode0_enabled,1'b0});
    reply.data.push_back(timing_frequency);
    reply.data.push_back(timing_inaccuracy);
    return reply;
  endfunction
  bit peripheral_reset_keeps_address=1;
  time peripheral_reset_recovery=1ms,whole_reset_recovery=1s;
  byte unsigned peripheral_reset_return='1,whole_reset_return='1;
  bit reset_action_valid,reset_escalation,rstact_direct_valid;
  byte unsigned reset_action,rstact_direct_selector;
  byte unsigned last_target_reset;
  longint unsigned target_reset_patterns;
  int unsigned reset_pattern_serial;
  logic reset_previous_scl,reset_previous_sda;
  bit reset_frame_active,reset_clear_on_clock;
  int unsigned reset_low_transitions;
  bit reset_low_invalid;
  bit [1:0] reset_pattern_stage;
  realtime reset_last_edge;

  function automatic bit rstact_action_supported(input byte unsigned selector);
    return selector inside {0,1} || (selector==2 && whole_target_reset_supported);
  endfunction

  function automatic bit rstact_read_supported(input logic [7:0] selector);
    if($isunknown(selector)) return 0;
    return rstact_action_supported(selector) || selector==8'h81 ||
           (selector==8'h82 && whole_target_reset_supported);
  endfunction

  function automatic bit rstact_target_ack(input bit rd,input bit virtual_target=0);
    if(!rstact_direct_valid) return 0;
    if(rstact_direct_selector==VIRTUAL_DETECT) return virtual_detect_enable && virtual_target;
    if(rstact_direct_selector==VIRTUAL_INDICATION) return rd;
    return rd?rstact_read_supported(rstact_direct_selector):
              rstact_action_supported(rstact_direct_selector);
  endfunction

  function automatic packet rstact_response(input octet_t selector,input bit virtual_target=0);
    packet reply;
    reply=new();
    case(selector)
      8'h81: reply.data.push_back(peripheral_reset_return);
      8'h82: reply.data.push_back(whole_reset_return);
      VIRTUAL_DETECT: reply.data.push_back(32'(virtual_detect_flag));
      VIRTUAL_INDICATION: reply.data.push_back(32'(virtual_detect_enable && virtual_target));
      default: reply.data.push_back(reset_action_valid?reset_action:8'h80);
    endcase
    return reply;
  endfunction

  // The detector can still trigger while the SDR or HDR service is blocked.
  always @(scl or sda or negedge rst_n) begin
    if(rst_n!==1 || !target_reset_enable) begin
      reset_pattern_serial=0;
      reset_pattern_stage=0;
      reset_low_transitions=0;
      reset_low_invalid=0;
      reset_frame_active=0;
      reset_clear_on_clock=0;
      reset_action_valid=0;
      reset_last_edge=$realtime;
    end else if(scl!==reset_previous_scl) begin
      if(scl===1'b0) begin
        if(reset_clear_on_clock) reset_action_valid=0;
        reset_clear_on_clock=0;
        reset_low_transitions=0;
        reset_low_invalid=$isunknown(sda) || reset_previous_scl!==1'b1;
        reset_pattern_stage=0;
      end else begin
        reset_pattern_stage=(scl===1'b1 && !reset_low_invalid &&
            reset_low_transitions==14 && sda===1'b1 && $realtime-reset_last_edge>=32ns)?1:0;
      end
      reset_last_edge=$realtime;
    end else if(sda!==reset_previous_sda) begin
      if(scl===1'b0) begin
        if($isunknown({sda,reset_previous_sda}) || $realtime-reset_last_edge<32ns)
          reset_low_invalid=1;
        if(reset_low_transitions || sda===1'b0) begin
          if(reset_low_transitions<15) reset_low_transitions++;
        end
      end else if(scl===1'b1 && !$isunknown({sda,reset_previous_sda})) begin
        if(sda===1'b0) begin
          if(reset_pattern_stage==1 && $realtime-reset_last_edge>=32ns)
            reset_pattern_stage=2;
          else begin
            reset_pattern_stage=0;
            if(!reset_frame_active) reset_clear_on_clock=1;
          end
          reset_frame_active=1;
        end else begin
          if(reset_pattern_stage==2 && $realtime-reset_last_edge>=32ns)
            reset_pattern_serial++;
          reset_pattern_stage=0;
          reset_frame_active=0;
          reset_clear_on_clock=0;
        end
      end else reset_pattern_stage=0;
      reset_last_edge=$realtime;
    end
    reset_previous_scl=scl;
    reset_previous_sda=sda;
  end
  bit [255:0] supported_bus_contexts='0;
  bit [255:0] active_bus_contexts='0;
  int unsigned hdr_bt_bus_context_data_bytes[bit [7:0]];

  bit [15:0] reset_mwl='1,reset_mrl='1,mwl_min=1,mrl_min=1,mwl_max='1,mrl_max='1;
  bit [7:0] reset_mibi=0;
  bit [15:0] max_write_length='1,max_read_length='1;
  bit [7:0] max_ibi_length=0;

  function automatic bit direct_length_ccc(input bit [7:0] code);
    return length_limits_enable && code inside {[8'h89:8'h8c]};
  endfunction

  function automatic void apply_length_limit(input packet q,input bit broadcast);
    int first,count;
    bit read_limit,include_ibi;
    logic [15:0] candidate;
    if(q.code) return;
    first=broadcast?1:0;
    count=q.data.size()-first;
    read_limit=q.meta inside {8'h0a,8'h8a};
    include_ibi=read_limit && count==3;
    if((count!=2 && !include_ibi) || (include_ibi && !broadcast && !bcr[2])) begin
      q.code=2; return;
    end
    candidate={q.data[first][7:0],q.data[first+1][7:0]};
    if($isunknown(candidate) || (include_ibi && $isunknown(q.data[first+2][7:0]))) begin
      q.code=2; return;
    end
    if(read_limit) begin
      if(candidate || !include_ibi) begin
        if(candidate<mrl_min || candidate>mrl_max) begin q.code=2; return; end
        max_read_length=candidate;
      end
      if(include_ibi && bcr[2]) max_ibi_length=q.data[first+2][7:0];
    end else begin
      if(candidate<mwl_min || candidate>mwl_max) begin q.code=2; return; end
      max_write_length=candidate;
    end
  endfunction

  function automatic void reset_length_limits();
    max_write_length=reset_mwl;
    max_read_length=reset_mrl;
    max_ibi_length=reset_mibi;
  endfunction
  typedef struct {
    bit hot,role_request,timed,pending_read,pending_reminder,pending_hdr_bt,pending_hdr_ddr;
    logic [31:0] pending_command;
    int unsigned timing_epoch;
    realtime event_ns;
    byte unsigned payload[$];
    byte unsigned read_bytes[$];
    int unsigned retries,attempts;
  } event_request_t;
  event_request_t event_queue[$];
  bit pending_read_support,pending_read_notifications_enabled,pending_read_active;
  bit pending_read_hdr_bt,pending_read_hdr_ddr;
  logic [31:0] pending_read_command;
  octet_t pending_read_mdb;
  byte unsigned pending_read_data[$],pending_read_ibi[$];

  function automatic void clear_pending_read();
    pending_read_active=0;
    pending_read_hdr_bt=0;
    pending_read_hdr_ddr=0;
    pending_read_command=0;
    pending_read_data.delete();
    pending_read_ibi.delete();
    for(int i=event_queue.size()-1;i>=0;i--)
      if(event_queue[i].pending_reminder) event_queue.delete(i);
  endfunction

  function automatic packet take_pending_read(input bit consume=1);
    packet response;
    response=new();
    response.id=32'(pending_read_mdb);
    foreach(pending_read_data[i]) response.data.push_back(32'(pending_read_data[i]));
    if(consume) clear_pending_read();
    return response;
  endfunction
  bit [6:0] dynamic_addr;
  bit assigned,daa,direct_pending;
  bit group_getcaps_format1;
  int unsigned group_capacity=0;
  bit [127:0] group_addresses;

  function automatic bit valid_bridge_update(input bridge_targets_t candidate);
    foreach(candidate[i]) if(route_by_address.exists(candidate[i].dynamic_addr)) return 0;
    return 1;
  endfunction

  function automatic void apply_bridge_targets(input packet q);
    bridge_targets_t candidate;
    if(q.code) return;
    if(!decode_bridge_targets(dynamic_addr,q.data,candidate) || !valid_bridge_update(candidate)) begin
      q.code=2;
      return;
    end
    clear_bridge_targets();
    bridge_targets=candidate;
    foreach(candidate[i]) if(candidate[i].dynamic_addr!=0)
      bridge_endpoint_id[candidate[i].dynamic_addr]=candidate[i].endpoint_id;
  endfunction

  function automatic bit valid_route_update(input routing_entries_t candidate);
    foreach(candidate[i]) begin
      if(!supported_route_ids[candidate[i].route_id] ||
         candidate[i].dynamic_addr==static_addr ||
         (assigned && candidate[i].dynamic_addr==dynamic_addr) ||
         bridge_endpoint_id.exists(candidate[i].dynamic_addr)) return 0;
    end
    return 1;
  endfunction

  function automatic void apply_routes(input packet q);
    routing_entries_t candidate;
    if(q.code) return;
    if(!decode_routes(q.address[6:0],q.data,candidate) || !valid_route_update(candidate)) begin
      q.code=2;
      return;
    end
    clear_routes();
    configured_routes=candidate;
    foreach(candidate[i]) begin
      route_by_address[candidate[i].dynamic_addr]=candidate[i].route_id;
      route_counter[candidate[i].route_id]=candidate[i].start_count;
    end
  endfunction
  bit mlane_enabled,separate_group_ml;
  ml_formats_t hdr_bt_formats;
  octet_t hdr_bt_dynamic_format,hdr_bt_group_formats[address_t];
  logic [7:0] mlane_selector;

  function automatic bit valid_group_assignment(input logic [7:0] encoded_address);
    return !bridge_enable && !routing_enable && !$isunknown(encoded_address) && !encoded_address[0] &&
           legal_da(encoded_address[7:1]) &&
           !bridge_endpoint_id.exists(encoded_address[7:1]) &&
           !(encoded_address[7:1] inside {dynamic_addr,static_addr});
  endfunction

  function automatic void add_group_assignment(input address_t address);
    if(mlane_enabled && separate_group_ml && !group_addresses[address])
      hdr_bt_group_formats[address]=common_hdr_bt_format(hdr_bt_dynamic_format);
    group_addresses[address]=1;
  endfunction

  function automatic void clear_group_assignments(input bit one_group,input address_t address);
    if(one_group) begin
      group_addresses[address]=0;
      hdr_bt_group_formats.delete(address);
    end else begin
      group_addresses='0; hdr_bt_group_formats.delete();
    end
  endfunction

  function automatic bit configure_mlane(input ml_formats_t formats,input bit separate);
    if(running || !formats[0] || group_capacity>15 || (separate && !group_capacity)) return 0;
    for(int i=0;i<256;i++) if(formats[i] && !valid_hdr_bt_format(octet_t'(i))) return 0;
    if(formats[8'h1b] && !formats[8'h19]) return 0;
    mlane_enabled=1; separate_group_ml=separate; hdr_bt_formats=formats;
    return 1;
  endfunction

  function automatic bit lookup_hdr_bt_format(input address_t addr,output octet_t format);
    format=hdr_bt_dynamic_format;
    if(!mlane_enabled || !assigned) return 0;
    if(addr==dynamic_addr) return 1;
    if(!group_addresses[addr]) return 0;
    if(separate_group_ml) format=hdr_bt_group_formats[addr];
    return 1;
  endfunction

  function automatic bit mlane_ack(input logic [7:0] header,input bit group_match);
    if(!mlane_enabled || $isunknown(mlane_selector)) return 0;
    if(group_match) return !header[0] && separate_group_ml && mlane_selector==ML_HDR_BT;
    case(mlane_selector)
      ML_FORMATS: return header[0];
      ML_HDR_BT: return 1;
      ML_RESET: return !header[0] && hdr_bt_dynamic_format[7:3]==0;
      ML_GROUP_CAPS: return header[0] && group_capacity!=0;
      ML_GROUP_REPORT: return header[0] && separate_group_ml;
      default: return 0;
    endcase
  endfunction

  function automatic bit [3:1] mlane_probe_lanes();
    if(hdr_bt_formats[8'h03] || hdr_bt_formats[8'h1b] || hdr_bt_formats[8'h3b]) return 3'b111;
    if(hdr_bt_formats[8'h01] || hdr_bt_formats[8'h19]) return 3'b001;
    return '0;
  endfunction

  function automatic packet read_mlane(input logic [7:0] selector);
    packet reply;
    reply=new();
    case(selector)
      ML_FORMATS: begin
        for(int i=0;i<256;i++) if(hdr_bt_formats[i]) begin
          reply.data.push_back(ML_HDR_BT);
          reply.data.push_back(octet_t'(i));
        end
      end
      ML_HDR_BT: reply.data.push_back(hdr_bt_dynamic_format);
      ML_GROUP_CAPS: reply.data.push_back({2'b00,4'($countones(group_addresses)),
                                           1'b0,separate_group_ml});
      ML_GROUP_REPORT: begin
        reply.data.push_back(group_capacity);
        foreach(hdr_bt_group_formats[g]) begin
          reply.data.push_back(g);
          reply.data.push_back(ML_HDR_BT);
          reply.data.push_back(hdr_bt_group_formats[g]);
        end
        if(hdr_bt_group_formats.num()<group_capacity)
          repeat(3) reply.data.push_back(0);
      end
      default: ;
    endcase
    return reply;
  endfunction

  function automatic bit can_read_mlane(input logic [7:0] selector);
    return mlane_enabled && mlane_get_selector(selector) &&
           (selector!=ML_GROUP_CAPS || group_capacity!=0) &&
           (selector!=ML_GROUP_REPORT || separate_group_ml);
  endfunction

  function automatic bit mlane_format_allowed(input bit broadcast,group_match,
      input octet_t selector,input logic [7:0] format);
    return valid_hdr_bt_format(format) && hdr_bt_formats[format] &&
           (selector==ML_RESET || broadcast || (!group_match && hdr_bt_dynamic_format[7:3]==0) ||
            hdr_bt_dynamic_format[7:3]==format[7:3]);
  endfunction

  function automatic bit apply_mlane_format(input bit broadcast,group_match,
      input address_t address,input octet_t selector,input logic [7:0] format);
    if(!mlane_format_allowed(broadcast,group_match,selector,format)) return 0;
    if(group_match) hdr_bt_group_formats[address]=format;
    else begin
      if(broadcast || format[7:3]!=hdr_bt_dynamic_format[7:3] || selector==ML_RESET)
        foreach(hdr_bt_group_formats[g])
          hdr_bt_group_formats[g]=broadcast?format:common_hdr_bt_format(format);
      hdr_bt_dynamic_format=format;
    end
    return 1;
  endfunction

  function automatic void write_mlane(input packet q,input bit broadcast,group_match);
    int first,length;
    logic [7:0] format;
    first=broadcast?2:0;
    q.meta=broadcast?MLANE_BCAST:MLANE_DIRECT;
    q.side.push_back(mlane_selector);
    if(q.code) return;
    length=mlane_set_length(mlane_selector,group_match);
    if(length<0 || q.data.size()!=first+length) begin q.code=2; return; end
    format=length?q.data[first][7:0]:8'h00;
    if(!apply_mlane_format(broadcast,group_match,q.address[6:0],mlane_selector,format))
      q.code=2;
  endfunction

  function automatic bit group_ccc_read_target(input bit [7:0] header);
    return assigned && group_capacity && header[7:1]==dynamic_addr && header[0] &&
           direct_pending && group_getcaps_format1 && ccc==8'h95;
  endfunction

  function automatic bit group_ccc_continues(input byte unsigned command);
    return group_capacity && (command inside {8'h95,8'h9b,8'h9c});
  endfunction

  function automatic bit group_accepts_ccc(input byte unsigned command);
    return command inside {[8'h80:8'h85],8'h89,8'h8a,8'h92,8'h9c,MLANE_DIRECT,SETXTIME_DIRECT};
  endfunction
  bit reset_ibi_enabled=1,reset_join_enabled=1;
  bit ibi_enabled=1,join_enabled=1;
  bit reset_role_request_enabled,role_request_enabled;
  bit role_ready;
  bit role_precr_enable,role_delay_enable,role_capabilities_enable;
  bit role_capabilities_byte2,role_set_activity;
  bit [1:0] role_activity_state,bus_activity_hint;
  time activity_wake_latency[4]='{default:0};
  realtime activity_ready_at=0;
  longint unsigned activity_nacks=0;
  octet_t role_caps1,role_caps2,role_status_vendor;
  time role_topology_processing;
  realtime role_processing_until;
  bit role_stale,role_waiting_groups;
  logic [7:0] handoff_selector;
  bit handoff_selector_seen;

  function automatic bit configure_activity_wakeup(input time state1,state2,state3);
    if(running || $isunknown({state1,state2,state3}) ||
       state1>activity_interval(2'd1) || state2>activity_interval(2'd2) ||
       state3>activity_interval(2'd3)) return 0;
    activity_wake_latency='{0,state1,state2,state3};
    return 1;
  endfunction

  function automatic bit directed_activity_ccc(input byte unsigned command);
    return command inside {[8'h82:8'h85]};
  endfunction

  function automatic void apply_activity_hint(input bit [1:0] state_id);
    bus_activity_hint=state_id;
    activity_ready_at=$realtime;
    if(activity_wake_latency[state_id])
      activity_ready_at+=activity_interval(state_id);
  endfunction

  function automatic realtime begin_activity_wake();
    realtime wake_by;
    wake_by=$realtime+activity_wake_latency[bus_activity_hint];
    if(wake_by<activity_ready_at) activity_ready_at=wake_by;
    return activity_ready_at;
  endfunction

  function automatic bit role_delayed();
    return role_waiting_groups || $realtime<role_processing_until;
  endfunction

  function automatic bit mark_role_deep_sleep();
    if(!controller_capable() || !role_precr_enable || !role_capabilities_enable ||
       !role_capabilities_byte2 || !role_caps2[2]) return 0;
    role_stale=1; role_waiting_groups=0;
    advertised_topology.clear();
    return 1;
  endfunction

  function automatic bit role_ccc(input bit [7:0] command);
    return command inside {GETSTATUS,GETMXDS,GETCAPS};
  endfunction

  function automatic bit role_read_supported(input bit [7:0] command);
    if(!handoff_selector_seen) return command!=GETMXDS ||
        (controller_capable() && role_delay_enable) || bcr[0];
    if(command==GETSTATUS && handoff_selector===8'h00)
      return getstatus_enable || controller_capable();
    if(command==GETCAPS && handoff_selector===8'h00) return 1;
    if(command==GETCAPS && handoff_selector===VTCAPS) return bridge_enable || routing_enable;
    if(command==GETCAPS && handoff_selector===TESTPAT) return test_pattern_enable;
    if(!controller_capable() || handoff_selector!==ROLE_SELECTOR) return 0;
    case(command)
      GETSTATUS: return role_precr_enable;
      GETMXDS: return role_delay_enable;
      GETCAPS: return role_capabilities_enable || controller_pass_back_enabled();
      default: return 0;
    endcase
  endfunction

  function automatic bit [7:0] manager_bcr();
    return bcr | ((bridge_enable || routing_enable)?8'h10:8'h00);
  endfunction

  function automatic void apply_vendor_test_mode(input bit enabled);
    if(enabled && !vendor_test_active) vendor_test_pid=$urandom();
    vendor_test_active=enabled;
  endfunction

  function automatic packet virtual_capabilities(input bit [2:0] target_type);
    packet response;
    response=new();
    response.data.push_back({2'b00,virtual_detect_enable && target_reset_enable,2'b00,target_type});
    response.data.push_back(8'h04);
    return response;
  endfunction
  bit share_with_controller;
  wire local_controller_drives;
  wire local_pass_back_armed;

  function automatic bit controller_pass_back_ready();
    device_list_t roster;
    group_list_t groups;
    if(!controller_pass_back_enabled()) return 1;
    if(!advertised_topology.snapshot(roster) || roster[0].dynamic_addr==dynamic_addr ||
       roster[0].bcr[7:6]!=2'b01) return 0;
    return advertised_topology.for_controller(dynamic_addr,roster,groups);
  endfunction

  function automatic bit controller_pass_back_enabled();
    return share_with_controller && local_pass_back_armed===1;
  endfunction
  longint unsigned role_offers_committed;
  logic [7:0] last_role_response;

  function automatic bit retain_controller_address(input bit [6:0] address);
    if(!share_with_controller || local_controller_drives!==1 ||
       !controller_capable() || !legal_da(address) || rst_n!==1) return 0;
    dynamic_addr=address;
    assigned=1;
    return 1;
  endfunction

  function automatic bit controller_capable();
    return bcr[7:6]==2'b01;
  endfunction
  function automatic void receive_topology(input packet q);
    payload_t bytes;
    if(!q.data.size() || $isunknown(q.data[0][7:0])) return;
    if(!q.code && q.data.size()==1 && q.data[0] inside {8'h06,8'h07,8'h2c})
      advertised_topology.clear();
    if(!(q.data[0] inside {DEFTGTS,DEFGRPA})) return;
    q.meta=q.data[0];
    if(q.code) return;
    foreach(q.data[i]) if(i) bytes.push_back(q.data[i][7:0]);
    case(q.meta[7:0])
      DEFTGTS: begin
        if(!advertised_topology.accept_targets(bytes)) q.code=2;
        else if(controller_capable()) begin
          role_stale=0;
          role_waiting_groups=role_capabilities_enable && role_caps1[1] &&
                              !advertised_topology.complete();
          role_processing_until=$realtime+role_topology_processing;
        end
      end
      DEFGRPA: begin
        if(!advertised_topology.accept_group(bytes)) q.code=2;
        else if(controller_capable()) begin
          if(advertised_topology.complete()) role_waiting_groups=0;
          role_processing_until=$realtime+role_topology_processing;
        end
      end
      default: ;
    endcase
  endfunction
  function automatic void apply_target_event_mask(input logic [7:0] mask,input bit enabled);
    if(mask[0]) ibi_enabled=enabled;
    if(mask[1] && controller_capable()) role_request_enabled=enabled;
    if(mask[3]) join_enabled=enabled;
  endfunction

  function automatic bit directed_event_ccc(input byte unsigned code);
    return code inside {8'h80,8'h81};
  endfunction
  task automatic read_byte(output logic [7:0] v);
    for(int j=7;j>=0;j--) begin @(posedge scl); v[j]=sda; end
  endtask
  task automatic request_ibi(output bit accepted);
    bit [7:0] h;
    h={dynamic_addr,1'b1}; accepted=0;
    if(!assigned || !ibi_enabled) return;
    wait(sda && scl);
    if(!assigned || !ibi_enabled) return;
    sda_out=0; sda_oe=1;
    for(int j=7;j>=0;j--) begin
      @(negedge scl); sda_oe=!h[j]; @(posedge scl);
      if(h[j] && !sda) begin sda_oe=0; return; end
    end
    @(negedge scl); sda_oe=0; @(posedge scl); accepted=!sda;
  endtask

  task automatic idle();
    hdr_bt_sda_oe=0; hdr_bt_scl_oe=0;
    sda_out=0; sda_oe=0; direct_pending=0;
    sdr_recovery_active=0;
    sdr_read_data_driving=0;
  endtask

  bit sdr_idle_recovery_enable;
  bit te6_monitor_enable=0;
  bit te2_preserve_direct_ccc=0;
  bit sdr_read_data_driving=0;
  time sdr_hdr_exit_min_hold=0;
  bit sdr_recovery_active,sdr_entdaa_session;
  logic sdr_previous_scl,sdr_previous_sda;

  always @(scl or sda or negedge rst_n) begin
    if(rst_n!==1 || (sdr_previous_scl===1 && scl===1 && sdr_previous_sda===0 && sda===1))
      sdr_entdaa_session=0;
    sdr_previous_scl=scl;
    sdr_previous_sda=sda;
  end

  task automatic recover_sdr_target(input packet notice,input sdr_target_error_t fault);
    sdr_exit_detector detector;
    sdr_recovery_active=1;
    sda_oe=0;
    hdr_bt_sda_oe=0;
    hdr_bt_scl_oe=0;
    direct_pending=0;
    daa=0;
    sdr_entdaa_session=0;
    getstatus_format1=0;
    group_getcaps_format1=0;
    rstact_direct_valid=0;
    endxfer_defining_valid=0;
    handoff_selector_seen=0;
    handoff_selector='x;
    mlane_selector='x;
    if(getstatus_enable && assigned) status_protocol_error=1;
    notice.sdr_error=fault;
    notice.code=2;
    notice.count=notice.data.size();
    detector=new(scl,sda,$realtime);
    fork begin
      fork
        forever begin
          @(scl or sda);
          if(detector.observe(scl,sda,$realtime,sdr_hdr_exit_min_hold)) begin
            notice.sdr_recovery=SDR_RECOVERY_HDR_EXIT;
            break;
          end
        end
        begin
          if(!sdr_idle_recovery_enable) wait(1'b0);
          forever begin
            bit stable_high;
            stable_high=0;
            wait(sda===1 && scl===1);
            fork begin
              fork
                begin #(60us+1ps); stable_high=1; end
                wait(sda!==1 || scl!==1);
              join_any
              disable fork;
            end join
            if(stable_high && sda===1 && scl===1) begin
              notice.sdr_recovery=SDR_RECOVERY_IDLE;
              break;
            end
          end
        end
      join_any
      disable fork;
    end join
    sdr_recovery_active=0;
    notify_request(notice);
  endtask


  bit enable_hdr=0,write_ack=0,reject_next=0,crc_on_abort=0;
  bit hdr_ddr_ccc_enable;
  int unsigned hdr_ddr_ccc_max_bytes=4096;
  time hdr_ddr_boundary_min_hold=0;
  byte unsigned staged_setting,active_setting,defining_byte;
  bit staged_setting_valid,active_setting_valid,endxfer_defining_valid;
  int unsigned write_limit=0;

  function automatic bit supports_endxfer_selector(input bit read_en,input octet_t selector);
    if(!enable_hdr) return 0;
    case(selector)
      ENDXFER_SETUP: return !read_en || staged_setting_valid;
      ENDXFER_APPLY: return read_en?active_setting_valid:staged_setting_valid;
      default: return 0;
    endcase
  endfunction
  function automatic bit endxfer_address_ack(input bit read_en);
    return endxfer_defining_valid && supports_endxfer_selector(read_en,defining_byte);
  endfunction

  function automatic void apply_endxfer_write(input packet q,input octet_t selector,value);
    case(selector)
      ENDXFER_SETUP: begin
        if(!valid_ddr_endxfer(value)) q.code=2;
        else begin staged_setting=value; staged_setting_valid=1; end
      end
      ENDXFER_APPLY: begin
        if(value!=ENDXFER_APPLY || !staged_setting_valid) q.code=2;
        else begin
          active_setting=staged_setting; active_setting_valid=1;
          crc_on_abort=active_setting[7:6]==2'b01;
        end
      end
      default: q.code=2;
    endcase
  endfunction
  function automatic logic [1:0] ddr_parity(logic [15:0] word_value);
    return {^(word_value&16'haaaa),~^(word_value&16'h5555)};
  endfunction
  function automatic logic [4:0] ddr_crc(logic [4:0] crc,logic [15:0] word_value);
    for(int i=15;i>=0;i--) begin
      logic feedback;
      feedback=crc[4]^word_value[i]; crc<<=1; if(feedback) crc^=5'h05;
    end
    return crc;
  endfunction
  task automatic edge_bit(input bit drive,input logic value,output logic sample);
    sda_out=value; sda_oe=drive;
    @(scl); sample=sda; #1ps;
  endtask
  // Optional byte store for private SDR and selected HDR commands.
  typedef longint unsigned reg_addr_t;
  typedef struct {
    reg_addr_t base;
    int unsigned words;
    bit little_endian,read_only;
  } hdr_window_t;
  typedef struct {
    reg_addr_t base;
    int unsigned bytes;
    bit read_only;
  } hdr_bt_window_t;
  hdr_window_t hdr_windows[bit [6:0]];
  hdr_bt_window_t hdr_bt_windows[bit [31:0]];
  logic [7:0] registers[reg_addr_t];
  logic [7:0] register_fill='0;
  bit register_mode,register_lsb_first,register_read_only;
  reg_addr_t register_capacity,register_pointer;
  int unsigned pointer_bytes,read_bytes;
  longint unsigned register_reads=0,register_writes=0,rejected_writes=0;

  function automatic void configure_registers(input int unsigned width_bytes,
      input reg_addr_t capacity,input int unsigned max_read,
      input bit lsb_first=0);
    if(running || width_bytes<1 || width_bytes>4 || !capacity ||
       capacity>(64'd1<<(8*width_bytes)) || !max_read || max_read>65535 ||
       hdr_windows.num() || hdr_bt_windows.num()) $fatal(1,"Invalid I3C register configuration");
    register_mode=1; register_capacity=capacity; pointer_bytes=width_bytes;
    register_lsb_first=lsb_first; read_bytes=max_read; register_pointer=0;
  endfunction

  function automatic void map_hdr_window(input bit [6:0] command,
      input reg_addr_t base,input int unsigned words,
      input bit little_endian=0,read_only=0);
    if(running || !register_mode || !words || words>65535 ||
       base>=register_capacity || 2*words>register_capacity-base ||
       hdr_windows.exists(command)) $fatal(1,"Invalid I3C HDR window");
    hdr_windows[command]='{base,words,little_endian,read_only};
  endfunction

  function automatic void map_hdr_bt_window(input logic [31:0] command,
      input reg_addr_t base,input int unsigned bytes,input bit read_only=0);
    if(running || !register_mode || $isunknown({command,base,bytes}) || !bytes || bytes%2 ||
       bytes>32'h7ffffffe || bytes>hdr_bt_max_bytes ||
       base>=register_capacity || bytes>register_capacity-base ||
       hdr_bt_windows.exists(command)) $fatal(1,"Invalid I3C HDR-BT window");
    hdr_bt_windows[command]='{base,bytes,read_only};
  endfunction

  function automatic logic [7:0] reg_byte(input reg_addr_t addr);
    return registers.exists(addr)?registers[addr]:register_fill;
  endfunction

  function automatic void finish_private(input packet q);
    reg_addr_t addr;
    if(!q.write) begin
      register_pointer=(register_pointer+q.count)%register_capacity;
      register_reads+=q.count;
      return;
    end
    q.count=q.data.size();
    if(!q.count) return;
    addr=0;
    if(q.count<pointer_bytes) q.code=8;
    if(!q.code) for(int i=0;i<pointer_bytes;i++) begin
      if(register_lsb_first) addr|=reg_addr_t'(q.data[i][7:0])<<(8*i);
      else addr=(addr<<8)|q.data[i][7:0];
    end
    if(!q.code && (addr>=register_capacity ||
       (q.count>pointer_bytes && register_read_only))) q.code=8;
    if(q.code) begin rejected_writes++; return; end
    for(int i=pointer_bytes;i<q.count;i++) begin
      registers[addr]=q.data[i][7:0]; register_writes++;
      addr=(addr+1)%register_capacity;
    end
    register_pointer=addr;
  endfunction

  function automatic void finish_hdr(input packet q,input hdr_window_t win);
    if(!q.write) begin register_reads+=2*q.count; return; end
    if(!q.code && (q.count>win.words || win.read_only || register_read_only)) q.code=8;
    if(q.code) begin rejected_writes++; return; end
    foreach(q.data[i]) begin
      registers[win.base+2*i]=win.little_endian?q.data[i][7:0]:q.data[i][15:8];
      registers[win.base+2*i+1]=win.little_endian?q.data[i][15:8]:q.data[i][7:0];
      register_writes+=2;
    end
  endfunction

  function automatic packet read_target_information(input octet_t command,selector=0);
    packet response;
    bit status_selector,capability_selector,pending_ibi;
    bit [1:0] advertised_groups;
    response=new();
    status_selector=controller_capable() && role_precr_enable;
    capability_selector=controller_capable() &&
                         (role_capabilities_enable || controller_pass_back_enabled());
    if(command==GETCAPS && selector==VTCAPS) begin
      if(routing_enable || bridge_enable) response=virtual_capabilities(routing_enable?3'd3:3'd1);
    end else if(command==GETCAPS && selector==TESTPAT) begin
      if(test_pattern_enable)
        for(int i=3;i>=0;i--) response.data.push_back(FIXED_TEST_PATTERN[i*8+:8]);
    end else if(selector==ROLE_SELECTOR) begin
      case(command)
        GETSTATUS: if(status_selector) begin
          response.data.push_back(role_status_vendor);
          response.data.push_back({6'b0,role_delayed(),role_stale});
        end
        GETMXDS: if(controller_capable() && role_delay_enable)
          response.data.push_back({5'b0,role_set_activity,role_activity_state});
        GETCAPS: if(capability_selector) begin
          response.data.push_back({5'b0,role_caps1[2:0]});
          if(role_capabilities_byte2 || controller_pass_back_enabled())
            response.data.push_back({4'b0,role_caps2[3:2],controller_pass_back_enabled(),role_caps2[0]});
        end
        default: ;
      endcase
    end else if(selector==0) begin
      case(command)
        8'h8d: begin
          bit [47:0] reported_pid;
          reported_pid=daa_pid_valid?daa_pid:pid;
          for(int i=5;i>=0;i--) response.data.push_back(reported_pid[i*8+:8]);
        end
        8'h8e: response.data.push_back(manager_bcr());
        8'h8f: response.data.push_back(dcr);
        GETSTATUS: if(getstatus_enable || controller_capable()) begin
          foreach(event_queue[i])
            if(!event_queue[i].hot && !event_queue[i].role_request) pending_ibi=1;
          response.data.push_back(status_vendor);
          response.data.push_back({status_activity,status_protocol_error,1'b0,
                                  (pending_ibi?status_pending_irq:4'h0)});
        end
        GETMXDS: if(controller_capable() || bcr[0]) begin
          response.data.push_back({4'd12,controller_capable() && role_delay_enable,3'b0});
          response.data.push_back(8'h00);
        end
        GETCAPS: begin
          advertised_groups=(bridge_enable || routing_enable)?2'd0:
                             group_capacity>=3?2'd3:group_capacity[1:0];
          response.data.push_back({4'b0,hdr_bt_enable,2'b0,enable_hdr});
          response.data.push_back({2'b00,advertised_groups,4'h2});
          if(status_selector || capability_selector || bridge_enable || routing_enable || test_pattern_enable ||
             timing_control_enable || (pending_read_support && bcr[2]) ||
             hdr_bt_crc32_enable || hdr_bt_ccc_enable || mlane_enabled ||
             (enable_hdr && hdr_ddr_ccc_enable))
            response.data.push_back({timing_control_enable,pending_read_support && bcr[2],
                                     hdr_bt_enable && hdr_bt_crc32_enable,
                                     status_selector,
                                     capability_selector || bridge_enable || routing_enable || test_pattern_enable,
                                     2'b0,mlane_enabled});
          if((hdr_bt_enable && hdr_bt_ccc_enable) || (enable_hdr && hdr_ddr_ccc_enable))
            response.data.push_back({4'b0,hdr_bt_enable && hdr_bt_ccc_enable,
                                    2'b0,enable_hdr && hdr_ddr_ccc_enable});
        end
        default: ;
      endcase
    end
    return response;
  endfunction

  task automatic hdr_target(input bit header_received=0,input logic [19:0] header='x);
    packet q,r;
    logic [19:0] cmd;
    logic first,second,v;
    bit rd,mapped,pending_match,effective_write_ack,write_early_enabled;
    hdr_window_t win;
    q=new();
    q.code=0;
    if(header_received) cmd=header;
    else for(int i=19;i>=0;i--) edge_bit(0,0,cmd[i]);
    if(!assigned || $isunknown(cmd[9:3]) ||
       (cmd[9:3]!==dynamic_addr && !(group_capacity && !cmd[17] && group_addresses[cmd[9:3]]))) begin
      // Stay in HDR until the exit detector sees the four SDA drops.
      wait(1'b0);
    end
    rd=cmd[17]; q.meta=cmd[17:10]; q.address=cmd[9:3]; q.write=!rd;
    effective_write_ack=active_setting_valid?!active_setting[4]:write_ack;
    write_early_enabled=!active_setting_valid || !active_setting[5];
    if(cmd[19:18]!==1 || cmd[1:0]!==ddr_parity(cmd[17:2]) || cmd[0]!==1 ||
       $isunknown(cmd)) q.code=2;
    pending_match=rd && pending_read_active && pending_read_hdr_ddr &&
                  cmd[9:3]===dynamic_addr && cmd[17:10]===pending_read_command[7:0];
    mapped=!pending_match && register_mode && !$isunknown(cmd) && hdr_windows.exists(cmd[16:10]);
    if(pending_match) begin
      r=new();
      if(!q.code && (!length_limits_enable || pending_read_data.size()<=max_read_length)) begin
        for(int i=0;i<pending_read_data.size();i+=2) begin
          byte unsigned low_byte;
          low_byte=i+1<pending_read_data.size()?pending_read_data[i+1]:8'h00;
          r.data.push_back({16'b0,pending_read_data[i],low_byte});
        end
      end
    end else if(mapped) begin
      win=hdr_windows[cmd[16:10]];
      if(rd) begin
        r=new();
        for(int i=0;i<win.words;i++) begin
          logic [7:0] a,b;
          a=reg_byte(win.base+2*i); b=reg_byte(win.base+2*i+1);
          r.data.push_back(win.little_endian?{b,a}:{a,b});
        end
      end else if(win.read_only || register_read_only) q.code=8;
    end else if(rd && !take_key({1'b1,q.meta[7:0],q.address[6:0]},r)) next_reply(r);
    edge_bit(0,0,first);
    if((rd || effective_write_ack) && (reject_next || q.code || (rd && !r.data.size()))) begin
      reject_next=0; edge_bit(0,0,v); q.code=6; notify_request(q); return;
    end
    edge_bit(rd || effective_write_ack,0,second);
    if(first!==1 || second!==0) q.code=1;
    if(rd && pending_match && !q.code) begin
      q.side.push_back(32'(pending_read_mdb));
      clear_pending_read();
    end
    hdr_target_data(q,r,cmd[17:2],write_early_enabled);
    if(mapped) finish_hdr(q,win);
    notify_request(q);
  endtask

  task automatic hdr_target_data(input packet q,r,input logic [15:0] command,
      input bit write_early_enabled,input int unsigned max_words=0);
    logic [17:0] word_bits;
    logic [9:0] trailer;
    logic first,second,v;
    logic [4:0] crc;
    bit terminated;
    crc=ddr_crc(31,command);
    if(!q.write) begin
      foreach(r.data[k]) begin
        if(k) begin
          edge_bit(1,1,v); edge_bit(0,0,second);
          if(second===0) begin terminated=1; break; end
        end
        word_bits={r.data[k][15:0],ddr_parity(r.data[k][15:0])};
        for(int j=17;j>=0;j--) edge_bit(1,word_bits[j],v);
        crc=ddr_crc(crc,r.data[k][15:0]); q.data.push_back(r.data[k][15:0]);
      end
      if(!terminated) begin edge_bit(1,0,v); edge_bit(1,1,v); end
      if(!terminated || crc_on_abort) begin
        trailer={4'hc,crc,1'b1};
        for(int j=9;j>=0;j--) begin
          edge_bit(!terminated || j<6,trailer[j],v);
          if(terminated && j>=6 && v!==trailer[j]) q.code=3;
        end
      end
    end else begin
      forever begin
        for(int j=17;j>=0;j--) edge_bit(0,0,word_bits[j]);
        if($isunknown(word_bits) || word_bits[1:0]!==ddr_parity(word_bits[17:2])) q.code=2;
        crc=ddr_crc(crc,word_bits[17:2]); q.data.push_back(word_bits[17:2]);
        edge_bit(0,0,first);
        terminated=first && write_early_enabled && write_limit && q.data.size()>=write_limit;
        edge_bit(terminated,0,second);
        if(first===1'b0 || terminated) begin
          if(!terminated && second!==1'b1) q.code=1;
          break;
        end
        if(first!==1'b1) begin q.code=1; break; end
        if(second!==1) q.code=1;
        if(max_words && q.data.size()>=max_words) begin
          q.code=2;
          q.count=q.data.size();
          return;
        end
      end
      if(!terminated || crc_on_abort) begin
        for(int j=9;j>=0;j--) edge_bit(0,0,trailer[j]);
        if(trailer!=={4'hc,crc,1'b1}) q.code=3;
      end
    end
    sda_oe=0; q.count=q.data.size();
    if(terminated && !q.code) q.code=7;
  endtask
  task automatic respond();
    packet q,r;
    realtime wake_deadline;
    do @(negedge sda); while(scl!==1);
    wake_deadline=begin_activity_wake();
    forever begin
      logic [7:0] h,v;
      bit restart,enter_hdr,read_turnaround,private_regs,private_sdr,group_match;
      bit enter_bt,address_selected,wake_nack,bridge_match,route_match,static_route_manager;
      bit virtual_alias,virtual_direct,virtual_manager,suppress_virtual_notice;
      bit direct_ccc_segment,pending_sdr_selected,te2_hold_until_stop;
      bit [2:0] virtual_type;
      octet_t route_id;
      enter_hdr=0; enter_bt=0;
      q=new(); q.code=0; q.count=0; restart=0; read_turnaround=0;
      read_byte(h); q.address=h[7:1]; q.write=!h[0];
      if(sdr_entdaa_session && h!==8'hfd) begin
        // Keep SDA released through the NACK slot and the rest of the session.
        sda_oe=0;
        direct_pending=0;
        daa=0;
        sdr_recovery_active=1;
        q.id=h;
        q.code=2;
        q.sdr_error=SDR_ERROR_TE4;
        wait(!sdr_entdaa_session);
        sdr_recovery_active=0;
        q.sdr_recovery=SDR_RECOVERY_STOP;
        notify_request(q);
        return;
      end
      if(assigned && !sdr_entdaa_session && te0_header(h)) begin
        q.id=h;
        recover_sdr_target(q,SDR_ERROR_TE0);
        return;
      end
      group_match=!bridge_enable && !routing_enable && group_capacity && assigned && !$isunknown(h) &&
                  group_addresses[h[7:1]];
      if(h==8'hfc) begin
        daa=0; direct_pending=0; getstatus_format1=0; rstact_direct_valid=0;
        endxfer_defining_valid=0;
        handoff_selector_seen=0; handoff_selector='x; mlane_selector='x;
      end
      virtual_manager=(bridge_enable || routing_enable) && assigned && h[7:1]==dynamic_addr;
      virtual_alias=!$isunknown(h) &&
                    ((routing_enable && route_by_address.exists(h[7:1])) ||
                     (bridge_enable && assigned && bridge_endpoint_id.exists(h[7:1])));
      virtual_type=routing_enable && (virtual_manager || route_by_address.exists(h[7:1]))?3'd3:3'd1;
      virtual_direct=virtual_alias && direct_pending &&
                     ((h[0] && ccc==8'h8e) ||
                      (h[0] && ccc==GETCAPS &&
                       (!handoff_selector_seen || handoff_selector inside {8'h00,VTCAPS} ||
                        (handoff_selector===TESTPAT && test_pattern_enable))) ||
                      (target_reset_enable && ccc==RSTACT_DIRECT &&
                       rstact_direct_selector inside {8'h00,VIRTUAL_DETECT,VIRTUAL_INDICATION} &&
                       rstact_target_ack(h[0],1)));
      suppress_virtual_notice=0;
      bridge_match=bridge_enable && assigned && !direct_pending && !$isunknown(h) &&
                    bridge_endpoint_id.exists(h[7:1]);
      route_match=routing_enable && !direct_pending && !$isunknown(h) &&
                   route_by_address.exists(h[7:1]);
      if(route_match) route_id=route_by_address[h[7:1]];
      static_route_manager=routing_enable && direct_pending && ccc==SETROUTE &&
                           !h[0] && legal_da(static_addr) && h[7:1]==static_addr;
      address_selected=!$isunknown(h) && (bridge_match || static_route_manager || virtual_direct ||
          (route_match && (!h[0] || route_read_results.exists(route_id))) ||
          h==8'hfc || (h==8'hfd && sdr_entdaa_session && daa && !assigned) ||
          (direct_pending && ccc==8'h87 && !assigned && !h[0] &&
           static_addr>=8 && static_addr<120 && h[7:1]==static_addr) ||
          (group_match && !h[0] && (!direct_pending || (group_accepts_ccc(ccc) &&
            (ccc!=MLANE_DIRECT || mlane_ack(h,1)) &&
            (ccc!=ENDXFER_DIRECT || endxfer_address_ack(0)) &&
            (ccc!=SETXTIME_DIRECT || timing_control_enable)))) ||
          (assigned && h[7:1]==dynamic_addr && !(direct_pending && ccc==8'h87) &&
           !(direct_pending && group_capacity && ccc==8'h9b &&
             (h[0] || $countones(group_addresses)>=group_capacity)) &&
           !(direct_pending && group_capacity && ccc==8'h9c && h[0]) &&
           !(direct_pending && ccc==MLANE_DIRECT && !mlane_ack(h,0)) &&
           !(direct_pending && ccc inside {SETXTIME_DIRECT,GETXTIME} &&
             (!timing_control_enable || h[0]!=(ccc==GETXTIME))) &&
           !(direct_pending && role_ccc(ccc) && (controller_capable() || handoff_selector_seen) &&
             (!h[0] || !role_read_supported(ccc))) &&
           !(direct_pending && group_capacity && ccc==GETCAPS && (!h[0] ||
             (!group_getcaps_format1 && !handoff_selector_seen))) &&
           !(direct_pending && directed_event_ccc(ccc) && h[0]) &&
           !(direct_pending && directed_activity_ccc(ccc) && h[0]) &&
           !(direct_pending && ccc==SETBRGTGT && (!bridge_enable || h[0])) &&
           !(direct_pending && ccc==SETROUTE && (!routing_enable || h[0])) &&
           !(direct_pending && ccc==ENDXFER_DIRECT && !endxfer_address_ack(h[0])) &&
           !(h[0] && !direct_pending && pending_read_active &&
             !pending_read_hdr_bt && !pending_read_hdr_ddr &&
             length_limits_enable &&
             pending_read_data.size()>max_read_length) &&
           !(direct_pending && (bridge_enable || routing_enable) && ccc inside {8'h9b,8'h9c}) &&
           !(direct_pending && ccc==8'h91 && (!h[0] || !controller_capable() || !role_ready ||
             role_stale || role_delayed() || !controller_pass_back_ready())) &&
           !(direct_pending && getstatus_enable && getstatus_format1 && !h[0]) &&
           !(direct_pending && direct_length_ccc(ccc) && h[0]!=(ccc>=8'h8b)) &&
           !(target_reset_enable && direct_pending && ccc==8'h9a &&
             !rstact_target_ack(h[0],virtual_manager))));
      @(negedge scl);
      wake_nack=address_selected && $realtime<wake_deadline;
      if(!address_selected || wake_nack) begin
        if(wake_nack) activity_nacks++;
        // Preserve multi-target CCC context across another target's segment.
        if(direct_pending && ((ccc inside {8'h8d,8'h8e,8'h8f,SETXTIME_DIRECT,GETXTIME,8'h91}) || directed_event_ccc(ccc) ||
                              directed_activity_ccc(ccc) || ccc inside {SETBRGTGT,SETROUTE,ENDXFER_DIRECT} ||
                              (getstatus_enable && getstatus_format1) || role_ccc(ccc) || direct_length_ccc(ccc) ||
                              (target_reset_enable && ccc==8'h9a) || ccc==MLANE_DIRECT || group_ccc_continues(ccc)) &&
           !$isunknown(h)) begin
          forever begin
            @(sda);
            if(scl===1) begin restart=sda===0; break; end
          end
          if(restart) continue;
        end
        direct_pending=0; return;
      end
      sda_out=0; sda_oe=1; @(posedge scl); @(negedge scl); sda_oe=0;
      if(target_reset_enable && direct_pending && ccc==8'h90 && h[7:1]!=7'h7e)
        reset_escalation=0;
      if(target_reset_enable && direct_pending && ccc==8'h9a && h[7:1]!=7'h7e) begin
        if(!(rstact_direct_selector inside {VIRTUAL_DETECT,VIRTUAL_INDICATION}))
          reset_escalation=0;
        if(!h[0] && rstact_direct_selector!=VIRTUAL_DETECT) begin
          reset_action=rstact_direct_selector; reset_action_valid=1;
        end
      end
      if(h==8'hfd && sdr_entdaa_session && daa) begin
        bit [63:0] stream;
        stream={vendor_test_active?{pid[47:33],1'b1,vendor_test_pid}:pid,manager_bcr(),dcr};
        for(int i=63;i>=0;i--) begin
          sda_oe=!stream[i]; @(posedge scl);
          if(stream[i] && !sda) begin sda_oe=0; return; end
          @(negedge scl);
        end
        sda_oe=0; read_byte(v); @(negedge scl);
        if((^v)===1 && legal_da(v[7:1]) && !route_by_address.exists(v[7:1])) begin
          dynamic_addr=v[7:1]; assigned=1; daa=0; sda_oe=1;
          daa_pid=stream[63:16]; daa_pid_valid=1;
          @(posedge scl); @(negedge scl); sda_oe=0;
        end else q.code=2;
        q.data.push_back(v); notify_request(q); return;
      end
      private_sdr=assigned && (h[7:1]==dynamic_addr || group_match) &&
                  h[7:1]!=7'h7e && !direct_pending;
      private_regs=register_mode && private_sdr;
      direct_ccc_segment=direct_pending && h[7:1]!=7'h7e;
      if(bridge_match) begin
        q.meta=0;
        q.side.push_back(32'(bridge_endpoint_id[h[7:1]]));
      end
      if(route_match) begin
        q.meta=0;
        q.side.push_back(32'(route_id));
        q.side.push_back(32'(route_counter[route_id]));
        q.side.push_back(route_revision);
      end
      if(direct_pending && h[7:1]!=7'h7e) begin
        q.meta=ccc;
        direct_pending=(ccc inside {8'h8d,8'h8e,8'h8f,SETXTIME_DIRECT,GETXTIME}) || directed_event_ccc(ccc) ||
                       directed_activity_ccc(ccc) || ccc inside {SETBRGTGT,SETROUTE,ENDXFER_DIRECT} ||
                       (ccc==8'h8e && (bridge_enable || routing_enable)) ||
                       (getstatus_enable && getstatus_format1) || role_ccc(ccc) || direct_length_ccc(ccc) ||
                       (target_reset_enable && ccc==8'h9a) || ccc==MLANE_DIRECT || group_ccc_continues(ccc);
      end
      fork
        begin
          if(h[0]) begin
            int unsigned tx_count;
            bit [3:1] probe_lanes;
            if(q.meta==GETCAPS && handoff_selector_seen && handoff_selector===VTCAPS &&
               (virtual_manager || virtual_alias)) begin
              r=virtual_capabilities(virtual_type);
            end else if(q.meta==GETCAPS && handoff_selector_seen && handoff_selector===TESTPAT) begin
              r=read_target_information(GETCAPS,TESTPAT);
            end else if(virtual_alias && q.meta==8'h8e) begin
              r=new(); r.data.push_back(8'h10);
            end else if(virtual_alias && q.meta==GETCAPS) begin
              r=new(); r.data='{8'h00,8'h02,8'h08};
            end else if(route_match) begin
              r=route_read_results[route_id].pop_front();
              if(!route_read_results[route_id].size()) route_read_results.delete(route_id);
              q.side[1]=r.id;
            end else if(private_sdr && h[7:1]==dynamic_addr && pending_read_active &&
                        !pending_read_hdr_bt && !pending_read_hdr_ddr) begin
              r=take_pending_read(!te6_monitor_enable);
              pending_sdr_selected=te6_monitor_enable;
              q.side.push_back(r.id);
              private_regs=0;
            end else if(private_regs) begin
              r=new();
              for(int i=0;i<read_bytes;i++)
                r.data.push_back(reg_byte((register_pointer+i)%register_capacity));
            end else if(q.meta==MLANE_DIRECT) begin
              q.side.push_back(mlane_selector);
              r=read_mlane(mlane_selector);
              if(mlane_selector===ML_HDR_BT) probe_lanes=mlane_probe_lanes();
            end else if(handoff_selector_seen && handoff_selector===ROLE_SELECTOR &&
                       role_ccc(q.meta[7:0])) begin
              r=read_target_information(q.meta[7:0],handoff_selector);
            end else if(q.meta==GETCAPS && (group_ccc_read_target(h) || controller_capable() ||
                       hdr_bt_enable || (enable_hdr && hdr_ddr_ccc_enable) ||
                       virtual_manager || pending_read_support ||
                       timing_control_enable)) begin
              r=read_target_information(GETCAPS);
            end else if(q.meta==GETMXDS && (controller_capable() || bcr[0])) begin
              r=read_target_information(GETMXDS);
            end else if(q.meta==8'h91) begin
              r=new(); r.data.push_back({dynamic_addr,~^dynamic_addr});
            end else if(q.meta inside {[8'h8d:8'h8f]}) begin
              r=read_target_information(q.meta[7:0]);
            end else if(length_limits_enable && q.meta inside {8'h8b,8'h8c}) begin
              logic [15:0] limit;
              limit=(q.meta==8'h8b) ? max_write_length : max_read_length;
              r=new();
              r.data.push_back(limit[15:8]); r.data.push_back(limit[7:0]);
              if(q.meta==8'h8c && bcr[2]) r.data.push_back(max_ibi_length);
            end else if(timing_control_enable && q.meta==GETXTIME) begin
              r=timing_response();
            end else if(target_reset_enable && q.meta==RSTACT_DIRECT) begin
              r=rstact_response(rstact_direct_selector,virtual_manager || virtual_alias);
            end else if((getstatus_enable || controller_capable()) && getstatus_format1 && q.meta==GETSTATUS) begin
              r=read_target_information(GETSTATUS);
            end else if(enable_hdr && q.meta==8'he0) begin
              r=new(); r.data.push_back(1);
            end else if(q.meta==ENDXFER_DIRECT) begin
              r=new();
              r.data.push_back(defining_byte==ENDXFER_SETUP?staged_setting:active_setting);
            end else if(!take_key({1'b0,q.meta[7:0],q.address[6:0]},r)) next_reply(r);
            tx_count=r.data.size();
            if(length_limits_enable && private_sdr && max_read_length<tx_count)
              tx_count=max_read_length;
            for(int i=0;i<tx_count;i++) begin
              sdr_read_data_driving=1;
              sda_oe=1;
              for(int j=7;j>=0;j--) begin
                sda_out=r.data[i][j];
                if(probe_lanes) begin
                  hdr_bt_sda_out={3{r.data[i][j]}};
                  hdr_bt_sda_oe=probe_lanes;
                end
                @(posedge scl);
                if(te6_monitor_enable && sda!==r.data[i][j]) begin
                  q.sdr_error=SDR_ERROR_TE6;
                  q.code=2;
                  sdr_recovery_active=1;
                  @(negedge scl);
                  sda_oe=0;
                  hdr_bt_sda_oe=0;
                  break;
                end
                @(negedge scl);
              end
              sdr_read_data_driving=0;
              if(q.sdr_error==SDR_ERROR_TE6) break;
              read_turnaround=1;
              sda_out=0; sda_oe=(i+1==tx_count);
              if(probe_lanes) hdr_bt_sda_out='0; // The format response is one byte, so T is zero.
              @(posedge scl); @(negedge scl);
              if(probe_lanes) hdr_bt_sda_oe='0;
              read_turnaround=0;
              q.data.push_back(r.data[i][7:0]); q.count++;
              if(sda!==1) begin
                if(i+1<tx_count) q.code=4;
                sda_oe=0; break;
              end
              sda_oe=0;
            end
          end else forever begin
            read_byte(v); @(posedge scl);
            if($isunknown(v) || sda!==~^v) begin
              q.code=2;
              if(getstatus_enable && assigned) status_protocol_error=1;
              if(h===8'hfc && !q.data.size()) begin
                q.data.push_back(v);
                q.sdr_error=SDR_ERROR_TE1;
                break;
              end
              q.sdr_error=SDR_ERROR_TE2;
              q.side.push_back({23'b0,v,sda});
              te2_hold_until_stop=(h===8'hfc) || (direct_ccc_segment && !te2_preserve_direct_ccc);
              sdr_recovery_active=1;
              break;
            end
            if((q.meta inside {SETBRGTGT,SETROUTE} && q.data.size()==766) ||
               (route_match && q.data.size()>=route_max_bytes)) q.code=2;
            else q.data.push_back(v);
            if(h==8'hfc && q.data.size()>1) begin
              getstatus_format1=0;
              group_getcaps_format1=0;
              if(role_ccc(ccc)) begin
                handoff_selector_seen=1;
                handoff_selector=q.data.size()==2 && !q.code ? v : 'x;
                getstatus_format1=ccc==GETSTATUS && handoff_selector===8'h00;
              end
            end
            if(target_reset_enable && h==8'hfc && ccc==8'h9a && q.data.size()>1) begin
              rstact_direct_valid=q.data.size()==2 && !q.code;
              if(rstact_direct_valid) rstact_direct_selector=v;
            end
            if(h==8'hfc && ccc inside {MLANE_BCAST,MLANE_DIRECT} && q.data.size()>1 &&
               (q.data.size()==2 || ccc==MLANE_DIRECT))
              mlane_selector=q.data.size()==2 && !q.code?v:'x;
            if(enable_hdr && h==8'hfc && ccc==ENDXFER_DIRECT && q.data.size()>1) begin
              defining_byte=v;
              endxfer_defining_valid=q.data.size()==2 && !q.code;
            end
            if((q.meta inside {8'h87,8'h88}) && q.data.size()==1) begin
              if(!q.code && !$isunknown(v) && !v[0] && legal_da(v[7:1]) &&
                 !bridge_endpoint_id.exists(v[7:1]) && !route_by_address.exists(v[7:1])) begin
                dynamic_addr=v[7:1]; assigned=1; daa=0;
              end else q.code=2;
            end
            if(h==8'hfc && q.data.size()==1 && !q.code && !$isunknown(v)) begin
              ccc=v; direct_pending=v[7];
              getstatus_format1=v==8'h90;
              group_getcaps_format1=v==8'h95;
              if(v==8'h23) begin
                @(negedge scl); enter_hdr=1; enter_bt=1; break;
              end
              if(enable_hdr && v==8'h20 && !q.code) begin
                @(negedge scl); enter_hdr=1; break;
              end
              if(v==8'h07) begin
                sdr_entdaa_session=1;
                if(!assigned) daa=1;
              end
              if(v==8'h06) begin
                assigned=0; daa=0; group_addresses='0; hdr_bt_group_formats.delete();
                daa_pid_valid=0;
                clear_pending_read();
                for(int i=event_queue.size()-1;i>=0;i--)
                  if(event_queue[i].pending_read) event_queue.delete(i);
                clear_bridge_targets();
                clear_routes();
              end
            end
          end
          if(!enter_hdr && q.sdr_error!=SDR_ERROR_TE1) wait(1'b0);
        end
        begin
          forever begin
            @(sda);
            if(scl===1 && !read_turnaround && !(te6_monitor_enable && sdr_read_data_driving) &&
               (!te2_hold_until_stop || sda===1'b1) &&
               (q.sdr_error!=SDR_ERROR_TE2 || !$isunknown(sda)) &&
               (!$isunknown(sda) || q.sdr_error!=SDR_ERROR_TE6)) begin
              restart=!sda;
              break;
            end
          end
        end
      join_any
      disable fork;
      sda_oe=0; hdr_bt_sda_oe='0;
      sdr_read_data_driving=0;
      if(q.sdr_error==SDR_ERROR_TE1) begin
        q.id=h;
        recover_sdr_target(q,SDR_ERROR_TE1);
        return;
      end
      if(q.sdr_error inside {SDR_ERROR_TE2,SDR_ERROR_TE6}) begin
        if(getstatus_enable && assigned) status_protocol_error=1;
        q.id=h;
        q.sdr_recovery=restart?SDR_RECOVERY_RESTART:SDR_RECOVERY_STOP;
        sdr_recovery_active=0;
        q.count=q.data.size();
        direct_pending=restart && direct_ccc_segment;
        notify_request(q);
        if(restart) continue;
        return;
      end
      if(pending_sdr_selected) clear_pending_read();
      if(length_limits_enable && private_sdr && q.write && q.data.size()>max_write_length) begin
        q.code=2;
        if(getstatus_enable) status_protocol_error=1;
      end
      if(target_reset_enable && h==8'hfc && q.data.size() &&
         q.data[0]==8'h2a && q.data.size()==2 && !q.code &&
         rstact_action_supported(q.data[1][7:0])) begin
        reset_action=q.data[1][7:0]; reset_action_valid=1; reset_escalation=0;
      end
      if(target_reset_enable && virtual_detect_enable) begin
        if(h==8'hfc && q.data.size()>=2 && q.data[0] inside {8'h2a,RSTACT_DIRECT}) begin
          suppress_virtual_notice=q.data[1] inside {VIRTUAL_DETECT,VIRTUAL_INDICATION};
          if(!q.code && q.data.size()==2 && q.data[0]==8'h2a && q.data[1]==0 &&
             virtual_detect_flag) begin
            virtual_detect_flag=0;
            suppress_virtual_notice=1;
          end
        end else if(q.meta==RSTACT_DIRECT) begin
          suppress_virtual_notice=rstact_direct_selector inside {VIRTUAL_DETECT,VIRTUAL_INDICATION};
          if(!q.code && q.write && !q.data.size()) begin
            if(rstact_direct_selector==VIRTUAL_DETECT) virtual_detect_flag=1;
            else if(rstact_direct_selector==0 && virtual_detect_flag) begin
              virtual_detect_flag=0;
              suppress_virtual_notice=1;
            end
          end
        end
      end
      if(mlane_enabled && q.write && !enter_hdr) begin
        if(h==8'hfc && q.data.size() && q.data[0]==MLANE_BCAST) write_mlane(q,1,0);
        else if(q.meta==MLANE_DIRECT) write_mlane(q,0,group_match);
      end
      if(group_capacity && q.write && !q.code && !enter_hdr) begin
        if(q.meta==8'h9b) begin
          if(q.data.size()!=1 || !valid_group_assignment(q.data[0][7:0])) q.code=2;
          else add_group_assignment(q.data[0][7:1]);
        end else if(q.meta==8'h9c) begin
          if(q.data.size()) q.code=2;
          else clear_group_assignments(group_match,h[7:1]);
        end else if(h==8'hfc && q.data.size()==1 && q.data[0]==8'h2c) begin
          clear_group_assignments(0,0);
          q.meta=8'h2c;
        end
      end
      if((capture_topology || controller_pass_back_enabled() ||
          (controller_capable() && role_precr_enable)) &&
         q.write && !enter_hdr) begin
        if(h==8'hfc) receive_topology(q);
        else if(!q.code) begin
          if(q.meta inside {8'h87,8'h88}) advertised_topology.clear();
          if(q.meta==8'h9b && q.data.size()==1 && !q.data[0][0])
            advertised_topology.membership_added(q.data[0][7:1]);
          if(q.meta==8'h9c && !q.data.size())
            advertised_topology.membership_reset(h[7:1]);
        end
      end
      if(private_regs) finish_private(q);
      if(q.write && q.meta==SETBRGTGT && bridge_enable) apply_bridge_targets(q);
      if(q.write && q.meta==SETROUTE && routing_enable) apply_routes(q);
      if(enable_hdr && q.write && !q.code && !enter_hdr) begin
        if(h==8'hfc && q.data.size() && q.data[0]==ENDXFER_BCAST) begin
          q.meta=ENDXFER_BCAST;
          if(q.data.size()!=3) q.code=2;
          else apply_endxfer_write(q,q.data[1][7:0],q.data[2][7:0]);
        end else if(q.meta==ENDXFER_DIRECT) begin
          if(q.data.size()!=1) q.code=2;
          else apply_endxfer_write(q,defining_byte,q.data[0][7:0]);
        end
      end
      if(q.write && !q.code && route_match) route_counter[route_id]++;
      if(q.write && !enter_hdr && h==8'hfc && q.data.size() && q.data[0]===SETAASA) begin
        q.meta=SETAASA;
        if(q.data.size()!=1) q.code=2;
        if(!q.code) begin
          advertised_topology.clear();
          if(setaasa_enable && !assigned && legal_da(static_addr)) begin
            dynamic_addr=static_addr; assigned=1; daa=0;
          end
        end
      end
      if(q.write && !enter_hdr && h==8'hfc && q.data.size() && q.data[0]===ENTTM) begin
        q.meta=ENTTM;
        if(q.data.size()!=2 || !(q.data[1] inside {0,1})) q.code=2;
        if(!q.code && vendor_test_enable) apply_vendor_test_mode(q.data[1][0]);
      end
      if(q.write && !enter_hdr && h==8'hfc && q.data.size() && q.data[0]==SETBUSCON) begin
        q.meta=SETBUSCON;
        if(q.data.size()<2) q.code=2;
        if(!q.code && supported_bus_contexts[q.data[1][7:0]])
          active_bus_contexts[q.data[1][7:0]]=1;
      end
      if(timing_control_enable && q.write && !enter_hdr &&
         ((h==8'hfc && q.data.size() && q.data[0]==SETXTIME_BCAST) ||
          (h!=8'hfc && q.meta==SETXTIME_DIRECT))) begin
        int first;
        first=h==8'hfc?1:0;
        if(first) q.meta=SETXTIME_BCAST;
        if(q.data.size()!=first+1 || !valid_timing_subcommand(q.data[first][7:0])) q.code=2;
        if(!q.code) apply_exchange_timing(q.data[first][7:0]);
      end
      if(timing_control_enable && !q.write && q.meta==GETXTIME && q.count==4 && !q.code)
        timing_counter_overflow=0;
      if(length_limits_enable && q.write && !enter_hdr) begin
        if(h==8'hfc && q.data.size() && q.data[0] inside {8'h09,8'h0a}) begin
          q.meta=q.data[0];
          apply_length_limit(q,1);
        end else if(h!=8'hfc && q.meta inside {8'h89,8'h8a}) apply_length_limit(q,0);
      end
      if((getstatus_enable || controller_capable()) && getstatus_format1 && !q.write && q.meta==GETSTATUS &&
         q.count==2 && !q.code) status_protocol_error=0;
      if(q.write && !q.code && !enter_hdr) begin
        if(h==8'hfc && q.data.size()==1 && q.data[0] inside {[8'h02:8'h05]}) begin
          apply_activity_hint(2'(q.data[0]-8'h02));
          q.meta=q.data[0];
        end else if(h!=8'hfc && !q.data.size() && q.meta inside {[8'h82:8'h85]})
          apply_activity_hint(2'(q.meta-8'h82));
      end
      if(q.write && !enter_hdr && ((h==8'hfc && q.data.size() && q.data[0] inside {8'h00,8'h01}) ||
              (h!=8'hfc && directed_event_ccc(q.meta[7:0])))) begin
        int mask_index;
        byte unsigned event_mask;
        bit enable_events;
        mask_index=(h==8'hfc) ? 1 : 0;
        if(h==8'hfc) q.meta=q.data[0];
        enable_events=!q.meta[0];
        if(q.data.size()!=mask_index+1) q.code=2;
        if(!q.code) begin
          event_mask=q.data[mask_index][7:0];
          apply_target_event_mask(event_mask,enable_events);
        end
      end
      if(h[0] && q.meta==8'h91 && q.count==1 && !q.code) begin
        last_role_response=q.data[0][7:0];
        q.side.push_back(32'(!restart));
        if(!restart) role_offers_committed++;
      end
      if(!suppress_virtual_notice) notify_request(q);
      if(enter_bt) begin
        receive_hdr_bt_message();
        return;
      end
      if(enter_hdr && hdr_ddr_ccc_enable) begin
        receive_hdr_ddr_cccs();
        return;
      end
      if(enter_hdr) begin
        fork
          hdr_target();
          begin
            int drops;
            drops=0;
            while(drops<4) begin
              @(negedge sda or posedge scl);
              if(scl===1) drops=0; else drops++;
            end
          end
        join_any
        disable fork;
        sda_oe=0;
        // A short or rejected command may finish before the exit pattern.
        wait(scl===1 && sda===1); return;
      end
      if(!restart) begin direct_pending=0; return; end
    end
  endtask

  // Single owner for normal target traffic and queued target requests.
  bit event_busy;
  int unsigned free_ticks=3,event_budget=0;
  longint unsigned event_timeouts;
  longint unsigned arbitration_losses,event_nacks,accepted_events;
  always @(sda or negedge rst_n) begin
    if(rst_n!==1) event_busy=0;
    else if(scl===1 && !$isunknown(sda)) event_busy=!sda;
  end

  function automatic bit queue_event(input bit hot,input byte unsigned payload[$],
                                     input int unsigned retries=0);
    event_request_t e;
    if((hot && payload.size()) || hot==assigned) return 0;
    e.hot=hot; e.role_request=0; e.timed=0; e.pending_read=0; e.pending_reminder=0;
    e.payload=payload; e.retries=retries; e.attempts=0;
    event_queue.push_back(e); return 1;
  endfunction

  function automatic bit queue_pending_read(input logic [7:0] mdb,
      input byte unsigned context_bytes[$],data[$],input int unsigned retries=0,
      input bit use_hdr_bt=0,input logic [31:0] hdr_command=0,input bit use_hdr_ddr=0);
    event_request_t e;
    if(rst_n!==1 || !assigned || !legal_da(dynamic_addr) || !bcr[2] ||
       !pending_read_support || !pending_read_notifications_enabled || pending_read_active ||
       !is_pending_read_mdb(mdb) || !data.size() ||
       (use_hdr_ddr && (use_hdr_bt || !enable_hdr || $isunknown(hdr_command) ||
                        hdr_command[31:8]!=0 || !hdr_command[7])) ||
       (use_hdr_bt && (!hdr_bt_enable || $isunknown(hdr_command) ||
                       data.size()+(data.size()%2)>hdr_bt_max_bytes)) ||
       (length_limits_enable && (data.size()>max_read_length ||
                                 (max_ibi_length && context_bytes.size()+1>max_ibi_length)))) return 0;
    foreach(event_queue[i]) if(event_queue[i].pending_read) return 0;
    e.hot=0; e.role_request=0; e.timed=0; e.pending_read=1; e.pending_reminder=0;
    e.pending_hdr_bt=use_hdr_bt;
    e.pending_hdr_ddr=use_hdr_ddr;
    e.pending_command=hdr_command;
    e.payload=context_bytes;
    e.payload.push_front(mdb);
    e.read_bytes=data;
    e.retries=retries; e.attempts=0;
    event_queue.push_back(e);
    return 1;
  endfunction

  function automatic bit queue_pending_read_reminder(input int unsigned retries=0);
    event_request_t reminder;
    if(rst_n!==1 || !assigned || !legal_da(dynamic_addr) || !bcr[2] ||
       !pending_read_active || !pending_read_notifications_enabled) return 0;
    foreach(event_queue[i]) if(event_queue[i].pending_read || event_queue[i].pending_reminder) return 0;
    reminder.hot=0; reminder.role_request=0; reminder.timed=0;
    reminder.pending_read=0; reminder.pending_reminder=1;
    reminder.payload=pending_read_ibi;
    reminder.attempts=0; reminder.retries=retries;
    event_queue.push_back(reminder);
    return 1;
  endfunction

  function automatic bit mode0_ibi_available();
    return timing_control_enable && timing_mode0_enabled && bcr[2] &&
           (!length_limits_enable || !max_ibi_length || max_ibi_length>=4);
  endfunction

  function automatic bit queue_mode0_ibi(input bit [4:0] event_code,
      input byte unsigned application_data[$],input int unsigned retries=0);
    event_request_t e;
    if(rst_n!==1 || !assigned || !legal_da(dynamic_addr) || !mode0_ibi_available()) return 0;
    e.hot=0; e.role_request=0; e.timed=1; e.pending_read=0; e.pending_reminder=0;
    e.retries=retries; e.attempts=0;
    e.event_ns=$realtime;
    e.timing_epoch=timing_mode_epoch;
    e.payload.push_back({3'b100,event_code});
    repeat(3) e.payload.push_back(0);
    foreach(application_data[i]) e.payload.push_back(application_data[i]);
    event_queue.push_back(e);
    return 1;
  endfunction

  function automatic bit queue_role_request(input int unsigned retries=0);
    event_request_t e;
    if(!assigned || !controller_capable() || !legal_da(dynamic_addr)) return 0;
    e.hot=0; e.role_request=1; e.timed=0; e.pending_read=0; e.pending_reminder=0;
    e.retries=retries; e.attempts=0;
    event_queue.push_back(e); return 1;
  endfunction

  function automatic bit event_is_enabled(input event_request_t e);
    if(e.hot) return join_enabled;
    if(!legal_da(dynamic_addr)) return 0;
    if(e.role_request) return controller_capable() && role_request_enabled;
    return ibi_enabled;
  endfunction

  task automatic await_event();
    int unsigned stable;
    stable=0;
    forever begin
      @(posedge clk);
      while(event_queue.size() && (event_queue[0].hot==assigned ||
            (event_queue[0].pending_read && !pending_read_notifications_enabled) ||
            (event_queue[0].pending_reminder &&
             (!pending_read_notifications_enabled || !pending_read_active)) ||
            (event_queue[0].timed && (!mode0_ibi_available() ||
             event_queue[0].timing_epoch!=timing_mode_epoch))))
        void'(event_queue.pop_front());
      if(!event_queue.size() || event_busy || sdr_recovery_active || sdr_entdaa_session ||
         scl!==1 || sda!==1 ||
         !event_is_enabled(event_queue[0])) begin
        stable=0; continue;
      end
      stable++;
      if(stable>=(free_ticks?free_ticks:1)) return;
    end
  endtask

  task automatic emit_event();
    packet notice;
    event_request_t e;
    bit [7:0] h;
    bit lost,ack;
    real tick_rate,tc1;
    e=event_queue[0]; e.attempts++;
    h=e.hot?8'h04:{dynamic_addr,!e.role_request};
    notice=new(); notice.address=h[7:1]; notice.meta={24'h800000,h};
    notice.code=0; notice.count=0;
    notice.id=e.attempts; notice.write=e.hot || e.role_request;
    // Sample all contenders on the same reference edge before asserting SDA.
    #1ps;
    sda_out=0; sda_oe=1;
    for(int j=7;j>=0;j--) begin
      @(negedge scl); sda_oe=!h[j]; @(posedge scl);
      if(sda!==h[j]) begin lost=1; sda_oe=0; break; end
    end
    if(lost) begin
      arbitration_losses++; notice.code=3;
    end else begin
      @(negedge scl); sda_oe=0; @(posedge scl); ack=sda===0;
      if(!ack) begin event_nacks++; notice.code=2; end
      else if(e.role_request) accepted_events++;
      else begin
        int unsigned payload_count;
        accepted_events++;
        if(e.timed) begin
          tick_rate=timing_actual_hz>0.0 ? timing_actual_hz : timing_frequency_hz(timing_frequency);
          tc1=($realtime-e.event_ns)*tick_rate/1.0e9;
        end
        payload_count=e.payload.size();
        if(length_limits_enable && !e.hot && bcr[2] && max_ibi_length && max_ibi_length<payload_count)
          payload_count=max_ibi_length;
        @(negedge scl);
        for(int i=0;i<payload_count;i++) begin
          bit last;
          last=i+1==payload_count;
          for(int j=7;j>=0;j--) begin
            sda_oe=1; sda_out=e.payload[i][j]; @(posedge scl); @(negedge scl);
          end
          notice.data.push_back(e.payload[i]); notice.count++;
          sda_out=0; sda_oe=last;
          @(posedge scl);
          if(e.pending_read && i==0) begin
            pending_read_active=1;
            pending_read_hdr_bt=e.pending_hdr_bt;
            pending_read_hdr_ddr=e.pending_hdr_ddr;
            pending_read_command=e.pending_command;
            pending_read_mdb=e.payload[0];
            pending_read_data=e.read_bytes;
            pending_read_ibi=e.payload;
          end
          if(e.timed && i==0) begin
            real tc2;
            int unsigned first_count,calibration_count;
            tc2=timing_count_calibration ? $floor(($realtime-e.event_ns)*tick_rate/1.0e9)-$floor(tc1) : 0.0;
            if(tc1>=65536.0 || tc2>=256.0 ||
               (tc1>=65535.0 && tc2>=255.0)) begin
              timing_counter_overflow=1;
              first_count=65535;
              calibration_count=255;
            end else begin
              first_count=int'($floor(tc1));
              calibration_count=int'(tc2);
            end
            e.payload[1]=first_count[7:0];
            e.payload[2]=first_count[15:8];
            e.payload[3]=calibration_count[7:0];
          end
          @(negedge scl);
          if(!last && sda!==1) begin notice.code=4; break; end
          sda_oe=0;
        end
      end
    end
    sda_oe=0; sda_out=0;
    if(!ack && e.attempts<=e.retries) event_queue[0]=e;
    else void'(event_queue.pop_front());
    notify_request(notice);
  endtask

  task automatic serve_one();
    bit claim;
    fork
      respond();
      begin await_event(); claim=1; end
    join_any
    disable fork;
    if(claim) begin
      if(!event_budget) emit_event();
      else begin
        bit finished;
        fork
          begin emit_event(); finished=1; end
          repeat(event_budget) @(posedge clk);
        join_any
        disable fork;
        if(!finished) begin
          packet q;
          event_request_t abandoned;
          sda_oe=0; sda_out=0;
          abandoned=event_queue.pop_front();
          event_timeouts++;
          q=new(); q.address=abandoned.hot?7'h02:dynamic_addr;
          q.meta={24'h800000,q.address[6:0],!(abandoned.hot || abandoned.role_request)};
          q.code=5; q.id=abandoned.attempts+1; q.write=abandoned.hot || abandoned.role_request;
          notify_request(q);
        end
      end
    end
  endtask

  task automatic apply_target_reset();
    packet observation;
    byte unsigned action;
    action=reset_action_valid?reset_action:
         (reset_escalation && whole_target_reset_supported?8'h02:8'h01);
    last_target_reset=action;
    target_reset_patterns++;
    reset_action_valid=0;
    reset_escalation=action==8'h01 && whole_target_reset_supported;
    if(action!=0) begin
      reset_epoch++; advertised_topology.clear(); last_role_response='x;
      role_stale=0; role_waiting_groups=0; role_processing_until=0; apply_activity_hint(0);
      activity_nacks=0;
      daa=0; ccc=0; direct_pending=0; getstatus_format1=0; rstact_direct_valid=0;
      sdr_entdaa_session=0;
      status_protocol_error=0;
      event_queue.delete();
      clear_pending_read();
      pending_read_notifications_enabled=0;
      register_pointer=0;
      reset_length_limits();
      vendor_test_active=0;
      active_bus_contexts='0; apply_exchange_timing(TIMING_EXIT); timing_counter_overflow=0;
      ibi_enabled=reset_ibi_enabled; join_enabled=reset_join_enabled;
      role_request_enabled=reset_role_request_enabled;
      staged_setting=0; active_setting=0; defining_byte=0; crc_on_abort=0;
      staged_setting_valid=0; active_setting_valid=0; endxfer_defining_valid=0;
      hdr_bt_dynamic_format=0;
      foreach(hdr_bt_group_formats[g]) hdr_bt_group_formats[g]=0;
      if(action==8'h02 || !peripheral_reset_keeps_address) begin
        assigned=0; dynamic_addr=0; group_addresses='0; hdr_bt_group_formats.delete();
        daa_pid_valid=0;
        clear_bridge_targets();
        clear_routes();
      end
      if(flush_on_reset) discard_queued();
    end
    observation=new();
    observation.meta=32'h4000002a;
    observation.side.push_back(action);
    notify_request(observation);
    if(action!=0) begin
      fork begin
        fork
          #((action==8'h02) ? whole_reset_recovery : peripheral_reset_recovery);
          wait(rst_n!==1);
        join_any
        disable fork;
      end join
    end
  endtask

  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    if(length_limits_enable && (!mwl_min || !mrl_min ||
       !(reset_mwl inside {[mwl_min:mwl_max]}) || !(reset_mrl inside {[mrl_min:mrl_max]})))
      $fatal(1,"Invalid I3C transfer length limits");
    running=1;
    active_bus_contexts='0; apply_exchange_timing(TIMING_EXIT); timing_counter_overflow=0;
    reset_length_limits();
    ibi_enabled=reset_ibi_enabled; join_enabled=reset_join_enabled;
    role_request_enabled=reset_role_request_enabled;
    idle();
    forever begin
      int unsigned seen_reset;
      wait(rst_n===1);
      seen_reset=reset_pattern_serial;
      fork
        begin
          forever begin
            if(share_with_controller) wait(local_controller_drives===0);
            fork begin
              fork
                begin forever serve_one(); end
                wait(share_with_controller && local_controller_drives!==0);
              join_any
              disable fork;
            end join
            idle();
          end
        end
        wait(rst_n!==1);
        wait(target_reset_enable && reset_pattern_serial!=seen_reset);
      join_any
      disable fork;
      idle();
      if(rst_n===1 && reset_pattern_serial!=seen_reset) begin
        apply_target_reset();
        if(rst_n===1) continue;
      end
      reset_action_valid=0; reset_escalation=0; rstact_direct_valid=0;
      virtual_detect_flag=0;
      staged_setting_valid=0; active_setting_valid=0; endxfer_defining_valid=0; crc_on_abort=0;
      vendor_test_active=0; daa_pid_valid=0;
      target_reset_patterns=0; last_target_reset=0;
      role_offers_committed=0; last_role_response='x;
      role_stale=0; role_waiting_groups=0; role_processing_until=0; apply_activity_hint(0);
      activity_nacks=0;
      daa=0; assigned=0; dynamic_addr=0; group_addresses='0; event_queue.delete();
      clear_pending_read();
      pending_read_notifications_enabled=0;
      clear_bridge_targets();
      clear_routes();
      hdr_bt_dynamic_format=0; hdr_bt_group_formats.delete();
      advertised_topology.clear();
      getstatus_format1=0; status_protocol_error=0; reset_length_limits();
      active_bus_contexts='0; apply_exchange_timing(TIMING_EXIT); timing_counter_overflow=0;
      ibi_enabled=reset_ibi_enabled; join_enabled=reset_join_enabled;
      role_request_enabled=reset_role_request_enabled;
      register_pointer=0;
      arbitration_losses=0; event_nacks=0; accepted_events=0; event_timeouts=0;
      reset_epoch++;
      if(flush_on_reset) discard_queued();
    end
  endtask
task automatic hot_join(output bit accepted);
  bit [7:0] h;
  accepted=0; if(assigned || !join_enabled) return;
  h=8'h04; wait(scl && sda);
  if(assigned || !join_enabled) return;
  sda_out=0; sda_oe=1;
  for(int j=7;j>=0;j--) begin
    @(negedge scl); sda_oe=!h[j]; @(posedge scl);
    if(h[j] && !sda) begin sda_oe=0; return; end
  end
  @(negedge scl); sda_oe=0; @(posedge scl); accepted=sda===0;
endtask
task automatic send_ibi(input byte unsigned payload[$],output bit accepted);
  request_ibi(accepted); if(!accepted) return;
  foreach(payload[i]) begin
    for(int j=7;j>=0;j--) begin
      if(i==0 || j!=7) @(negedge scl);
      sda_out=payload[i][j]; sda_oe=1; @(posedge scl);
    end
    @(negedge scl); sda_out=0; sda_oe=i+1==payload.size();
    @(posedge scl); @(negedge scl);
    if(sda!==1 || i+1==payload.size()) begin sda_oe=0; return; end
  end
  sda_oe=0;
endtask

  `include "i3c_hdr_bt_target.svh"
  `include "i3c_hdr_ddr_target.svh"

  longint unsigned last_ticket=0;
  task automatic notify_request(input packet q,input bit reactive=0);
    packet snapshot;
    last_ticket++;
    q.ticket=last_ticket; q.epoch=reset_epoch;
    q.needs_reply=reactive;
    snapshot=new q;

    requests.put(snapshot);
  endtask
  function automatic void discard_queued();
    packet old;
    by_key.delete();
    while(requests.try_get(old)) begin end
    while(replies.try_get(old)) begin end

  endfunction
endinterface
