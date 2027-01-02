// SPDX-License-Identifier: Apache-2.0
package i3c_topology_pkg;
  timeunit 1ns; timeprecision 1ps;

  localparam logic [7:0] DEFTGTS=8'h08, DEFGRPA=8'h2b, SETBUSCON=8'h0c, SETAASA=8'h29;

  function automatic bit valid_basic_bus_context(input logic [7:0] bus_context);
    return !$isunknown(bus_context) && (bus_context[7:6]!=0 || bus_context[4]);
  endfunction
  typedef bit [6:0] address_t;
  typedef bit [7:0] octet_t;
  typedef octet_t payload_t[$];
  typedef enum {
    DBR_TAKEN, DBR_BAD_ARGUMENT, DBR_NO_START, DBR_CLOCKED,
    DBR_LOST, DBR_BUS_INVALID, DBR_RESET
  } dbr_status_t;
  typedef enum {SDR_ERROR_NONE, SDR_ERROR_TE0, SDR_ERROR_TE1, SDR_ERROR_CE2,
                SDR_ERROR_TE6, SDR_ERROR_TE4, SDR_ERROR_TE2} sdr_error_t;
  typedef sdr_error_t sdr_target_error_t;
  typedef enum {SDR_RECOVERY_NONE, SDR_RECOVERY_HDR_EXIT, SDR_RECOVERY_IDLE,
                SDR_RECOVERY_STOP, SDR_RECOVERY_RESTART} sdr_recovery_t;

  function automatic bit te0_header(input logic [7:0] header);
    return header inside {8'h7c,8'hbc,8'hdc,8'hec,8'hf4,8'hf8,8'hfd,8'hfe};
  endfunction

  class sdr_exit_detector;
    logic previous_scl,previous_sda;
    realtime last_edge;
    int unsigned falls;
    bit stop_ready;
    function new(input logic scl,sda,input realtime now);
      previous_scl=scl;
      previous_sda=sda;
      last_edge=now;
      falls=0;
      stop_ready=0;
    endfunction
    function bit observe(input logic scl,sda,input realtime now,input time min_hold);
      bit exit_done;
      if(scl===previous_scl && sda===previous_sda) return 0;
      if($isunknown({scl,sda,previous_scl,previous_sda}) || now-last_edge<min_hold) begin
        falls=0;
        stop_ready=0;
      end else if(scl!=previous_scl) begin
        stop_ready=scl && !sda && falls==4;
        falls=0;
      end else if(!scl) begin
        if(!sda) falls++;
      end else begin
        exit_done=stop_ready && sda;
        stop_ready=0;
      end
      previous_scl=scl;
      previous_sda=sda;
      last_edge=now;
      return exit_done;
    endfunction
  endclass
  function automatic bit hdr_ccc_prohibited(input logic [7:0] opcode);
    return opcode inside {8'h06,8'h07,8'h0b,[8'h20:8'h27],8'h29,
                          [8'h86:8'h88],8'h8d,8'h91};
  endfunction

  function automatic bit hdr_ccc_retries_get(input octet_t opcode);
    return opcode inside {8'h8b,8'h8c,8'h8e,8'h8f,8'h90,8'h94,8'h95,8'h99};
  endfunction
  typedef struct {
    address_t address;
    bit read_en;
    payload_t data;
    int unsigned read_bytes;
  } ddr_ccc_endpoint_t;

  typedef struct {
    octet_t opcode;
    octet_t defining_byte;
    payload_t broadcast_data;
    ddr_ccc_endpoint_t endpoints[$];
  } ddr_ccc_t;

  typedef struct {
    address_t address;
    octet_t opcode;
    bit write_ack, early_write_end, crc_after_stop;
    int unsigned max_read_words;
    bit [15:0] words[$];
  } ddr_private_t;

  typedef enum {DDR_CCC_INDICATOR, DDR_CCC_SELECTOR, DDR_CCC_END, DDR_PRIVATE}
    ddr_phase_t;

  typedef struct {
    ddr_phase_t phase;
    address_t address;
    octet_t opcode;
    bit read_en;
    int unsigned status;
    payload_t data;
  } ddr_ccc_result_t;

  typedef struct {
    logic [6:0] source;
    logic [7:0] mdb;
    logic [7:0] context_bytes[$];
    bit context_truncated;
  } pending_read_notice_t;

  function automatic bit is_pending_read_mdb(input logic [7:0] mdb);
    return !$isunknown(mdb) && mdb[7:5]===3'b101;
  endfunction
  localparam octet_t GETSTATUS=8'h90, GETMXDS=8'h94, GETCAPS=8'h95, ROLE_SELECTOR=8'h91;
  localparam octet_t SETBRGTGT=8'h93, SETROUTE=8'h96;
  localparam octet_t VTCAPS=8'h93, VIRTUAL_DETECT=8'h04, VIRTUAL_INDICATION=8'h84;
  localparam octet_t ENTTM=8'h0b, TESTPAT=8'h5a;
  localparam octet_t ENDXFER_BCAST=8'h12, ENDXFER_DIRECT=8'h92;
  localparam octet_t ENDXFER_SETUP=8'hf7, ENDXFER_APPLY=8'haa;

  function automatic bit valid_ddr_endxfer(input logic [7:0] setting);
    return !$isunknown(setting) && setting[7:6] inside {2'b01,2'b11} && setting[3:0]==0;
  endfunction
  localparam logic [31:0] FIXED_TEST_PATTERN=32'ha55aa55a;
  localparam octet_t RSTACT_DIRECT=8'h9a;
  localparam octet_t SETXTIME_BCAST=8'h28,SETXTIME_DIRECT=8'h98,GETXTIME=8'h99;
  localparam octet_t TIMING_MODE0=8'hdf,TIMING_EXIT=8'hff;
  function automatic bit valid_timing_subcommand(input logic [7:0] subcommand);
    return subcommand===TIMING_MODE0 || subcommand===TIMING_EXIT;
  endfunction
  typedef struct {
    bit present,valid,overflow,used_nominal_frequency;
    logic [15:0] tc1;
    logic [7:0] tc2;
    realtime event_ns;
  } mode0_timestamp_t;

  class mode0_ibi_capture;
    realtime ack_ns,mdb_t_ns;
    time mdb_stall;
  endclass

  function automatic int unsigned timing_frequency_hz(input octet_t frequency);
    return frequency==0 ? 32000 : 500000*int'(frequency);
  endfunction

  typedef struct packed {
    bit mode0_supported,mode0_enabled,counter_overflow;
    int unsigned nominal_hz;
    octet_t inaccuracy_tenths_percent;
  } exchange_timing_profile_t;

  function automatic bit decode_exchange_timing(input logic [31:0] bytes_q,
                                                output exchange_timing_profile_t profile);
    profile='0;
    if($isunknown(bytes_q)) return 0;
    profile.mode0_supported=bytes_q[25];
    profile.mode0_enabled=bytes_q[17];
    profile.counter_overflow=bytes_q[23];
    profile.nominal_hz=timing_frequency_hz(bytes_q[15:8]);
    profile.inaccuracy_tenths_percent=bytes_q[7:0];
    return 1;
  endfunction

  function automatic mode0_timestamp_t decode_mode0_timestamp(input logic [7:0] payload[$],
      input realtime ack_ns,mdb_t_ns,input logic [7:0] nominal_frequency);
    mode0_timestamp_t stamp;
    stamp='{default:0};
    if(payload.size()<4 || payload[0][7:5]!==3'b100 ||
       $isunknown({payload[1],payload[2],payload[3]})) return stamp;
    stamp.present=1;
    stamp.tc1={payload[2],payload[1]};
    stamp.tc2=payload[3];
    stamp.overflow=stamp.tc1==16'hffff && stamp.tc2==8'hff;
    if(stamp.overflow || !stamp.tc1 || mdb_t_ns<=ack_ns) return stamp;
    if(stamp.tc2) begin
      stamp.event_ns=ack_ns-(mdb_t_ns-ack_ns)*stamp.tc1/stamp.tc2;
    end else begin
      if($isunknown(nominal_frequency)) return stamp;
      stamp.used_nominal_frequency=1;
      stamp.event_ns=ack_ns-1.0e9*stamp.tc1/timing_frequency_hz(nominal_frequency);
    end
    stamp.valid=1;
    return stamp;
  endfunction

  localparam octet_t MLANE_BCAST=8'h2d, MLANE_DIRECT=8'h9d;
  localparam octet_t ML_FORMATS=8'hff, ML_RESET=8'h7f, ML_HDR_BT=8'h23;
  localparam octet_t ML_GROUP_CAPS=8'h9b, ML_GROUP_REPORT=8'h9c;
  function automatic int mlane_set_length(input logic [7:0] selector,input bit group_address);
    if(selector===ML_HDR_BT) return 1;
    if(selector===ML_RESET && !group_address) return 0;
    return -1;
  endfunction

  function automatic bit mlane_get_selector(input logic [7:0] selector);
    return selector inside {ML_FORMATS,ML_HDR_BT,ML_GROUP_CAPS,ML_GROUP_REPORT};
  endfunction
  typedef bit [255:0] ml_formats_t;
  typedef struct packed {
    address_t addr;
    octet_t mode,format;
  } ml_group_format_t;
  typedef ml_group_format_t ml_group_formats_t[$];

  function automatic bit valid_hdr_bt_format(input logic [7:0] format);
    return !$isunknown(format) && format inside {8'h00,8'h01,8'h03,8'h19,8'h1b,8'h3b};
  endfunction

  function automatic bit [3:1] hdr_bt_extra_lanes(input logic [7:0] format);
    case(format[2:0])
      1: return 3'b001;
      3: return 3'b111;
      default: return '0;
    endcase
  endfunction

  class mlane_sdr_capture;
    logic [3:1][7:0] lane_data;
    logic [3:1] lane_t;
  endclass

  function automatic octet_t common_hdr_bt_format(input octet_t format);
    case(format[7:3])
      5'd3: return 8'h19;
      5'd7: return 8'h3b;
      default: return 0;
    endcase
  endfunction

  typedef struct packed {
    bit capabilities_valid,capabilities2_valid,delay_valid,precr_valid;
    bit single_lane_confirmed,lane_reset_sent;
    logic [7:0] crcaps1,crcaps2,crhdly;
    logic [15:0] precr;
  } handoff_profile_t;

  function automatic time activity_interval(input bit [1:0] state_id);
    case(state_id)
      2'd0: return 1us;
      2'd1: return 100us;
      2'd2: return 2ms;
      default: return 50ms;
    endcase
  endfunction

  typedef struct packed {
    address_t dynamic_addr;
    octet_t dcr,bcr;
    address_t static_addr;
  } device_t;
  typedef device_t device_list_t[$];

  typedef struct packed {
    address_t addr;
    octet_t descriptor;
    bit [127:0] members;
  } group_t;
  typedef group_t group_list_t[$];

  function automatic bit valid_dynamic(address_t address);
    return address inside {[8:119]} && !(address inside {7'h3e,7'h5e,7'h6e,7'h76});
  endfunction

  class pending_read_tracker;
    protected pending_read_notice_t pending[address_t];

    function bit record_notice(input pending_read_notice_t notice);
      if($isunknown(notice.source) || !valid_dynamic(notice.source) ||
         !is_pending_read_mdb(notice.mdb)) return 0;
      if(pending.exists(notice.source) && pending[notice.source].mdb!==notice.mdb) return 0;
      pending[notice.source]=notice;
      return 1;
    endfunction

    function bit take_notice(input address_t source,output pending_read_notice_t notice);
      notice.source='x; notice.mdb='x; notice.context_bytes.delete(); notice.context_truncated=0;
      if(!pending.exists(source)) return 0;
      notice=pending[source];
      pending.delete(source);
      return 1;
    endfunction

    function void forget_target(input address_t source);
      pending.delete(source);
    endfunction

    function void clear();
      pending.delete();
    endfunction
  endclass

  typedef struct packed {
    logic [6:0] dynamic_addr;
    logic [15:0] endpoint_id;
  } bridge_target_t;
  typedef bridge_target_t bridge_targets_t[$];

  function automatic bit valid_bridge_targets(input logic [6:0] bridge,
                                                input bridge_targets_t targets);
    bit [127:0] addresses;
    bit seen_id[shortint unsigned];
    if($isunknown(bridge) || !valid_dynamic(bridge) || targets.size()>255) return 0;
    addresses='0;
    foreach(targets[i]) begin
      if($isunknown(targets[i]) || seen_id.exists(targets[i].endpoint_id)) return 0;
      seen_id[targets[i].endpoint_id]=1;
      if(targets[i].dynamic_addr!=0) begin
        if(!valid_dynamic(targets[i].dynamic_addr) || targets[i].dynamic_addr==bridge ||
           addresses[targets[i].dynamic_addr]) return 0;
        addresses[targets[i].dynamic_addr]=1;
      end
    end
    return 1;
  endfunction

  function automatic bit decode_bridge_targets(input logic [6:0] bridge,
      input logic [31:0] words[$],output bridge_targets_t targets);
    bridge_targets_t candidate;
    targets.delete();
    if(words.size()<1 || $isunknown(words[0]) || words[0]>255 ||
       words.size()!=1+3*words[0]) return 0;
    foreach(words[i])
      if($isunknown(words[i]) || words[i]>255) return 0;
    for(int i=1;i<words.size();i+=3) begin
      if(words[i][0]) return 0;
      candidate.push_back('{words[i][7:1],{words[i+1][7:0],words[i+2][7:0]}});
    end
    if(!valid_bridge_targets(bridge,candidate)) return 0;
    targets=candidate;
    return 1;
  endfunction

  typedef struct packed {
    logic [6:0] dynamic_addr;
    logic [7:0] route_id,start_count;
  } routing_entry_t;
  typedef routing_entry_t routing_entries_t[$];

  function automatic bit valid_routes(input logic [6:0] manager,input routing_entries_t routes);
    bit [127:0] addresses;
    bit [255:0] ids;
    if($isunknown(manager) || !valid_dynamic(manager) || routes.size()>255) return 0;
    addresses='0; ids='0;
    foreach(routes[i]) begin
      if($isunknown(routes[i]) || !valid_dynamic(routes[i].dynamic_addr) ||
         routes[i].dynamic_addr==manager || addresses[routes[i].dynamic_addr] ||
         ids[routes[i].route_id]) return 0;
      addresses[routes[i].dynamic_addr]=1;
      ids[routes[i].route_id]=1;
    end
    return 1;
  endfunction

  function automatic bit decode_routes(input logic [6:0] manager,
      input logic [31:0] words[$],output routing_entries_t routes);
    routing_entries_t candidate;
    routes.delete();
    if(words.size()<1 || $isunknown(words[0]) || words[0]>255 ||
       words.size()!=1+3*words[0]) return 0;
    foreach(words[i]) if($isunknown(words[i]) || words[i]>255) return 0;
    for(int i=1;i<words.size();i+=3) begin
      if(words[i][0]) return 0;
      candidate.push_back('{words[i][7:1],words[i+1][7:0],words[i+2][7:0]});
    end
    if(!valid_routes(manager,candidate)) return 0;
    routes=candidate;
    return 1;
  endfunction

  typedef struct packed {
    logic [2:0] target_type;
    logic side_effects,shared_detect,has_second;
    logic [1:0] bus_context;
    logic address_remapping;
    logic [1:0] interrupt_forwarding;
  } virtual_caps_t;

  function automatic bit decode_virtual_caps(input logic [7:0] bytes_q[$],
                                              output virtual_caps_t caps);
    caps='0;
    if(!(bytes_q.size() inside {1,2}) || $isunknown(bytes_q[0])) return 0;
    if(bytes_q.size()==2 && $isunknown(bytes_q[1])) return 0;
    caps.target_type=bytes_q[0][2:0];
    caps.side_effects=bytes_q[0][4];
    caps.shared_detect=bytes_q[0][5];
    caps.has_second=bytes_q.size()==2;
    if(caps.has_second) begin
      caps.bus_context=bytes_q[1][4:3];
      caps.address_remapping=bytes_q[1][2];
      caps.interrupt_forwarding=bytes_q[1][1:0];
    end
    return 1;
  endfunction

  class topology;
    protected device_list_t devices;
    protected group_t groups[address_t];
    protected bit [127:0] target_addresses,group_addresses;

    function void clear();
      devices.delete(); groups.delete();
      target_addresses='0; group_addresses='0;
    endfunction

    function bit snapshot(output device_list_t result);
      result=devices;
      return devices.size()!=0;
    endfunction

    function bit lookup_group(input address_t addr,output group_t result);
      result='0;
      if(!groups.exists(addr)) return 0;
      result=groups[addr];
      return 1;
    endfunction

    function bit accept_targets(input payload_t bytes);
      device_list_t candidate;
      bit [127:0] active_addresses,static_addresses,legacy_addresses,targets,advertised_groups;
      bit secondary_present;
      if(!bytes.size() || bytes[0]<2 || bytes.size()!=1+4*int'(bytes[0])) return 0;
      for(int i=0;i<int'(bytes[0]);i++) begin
        device_t entry;
        int offset;
        offset=1+4*i;
        entry='{bytes[offset][7:1],bytes[offset+1],bytes[offset+2],bytes[offset+3][7:1]};
        if(bytes[offset][0]) return 0;
        if(entry.dynamic_addr) begin
          if(!valid_dynamic(entry.dynamic_addr) || active_addresses[entry.dynamic_addr]) return 0;
          active_addresses[entry.dynamic_addr]=1;
        end
        if(i==0) begin
          if(entry.dcr==8'hff || !entry.dynamic_addr || bytes[offset+3]!=8'hfc) return 0;
        end else if(entry.dcr==8'hff && entry.dynamic_addr) begin
          advertised_groups[entry.dynamic_addr]=1;
        end else begin
          if(bytes[offset+3][0]) return 0;
          if(entry.static_addr) begin
            if(!(entry.static_addr inside {[8:119]}) || static_addresses[entry.static_addr]) return 0;
            static_addresses[entry.static_addr]=1;
          end
          if(entry.dynamic_addr) begin
            targets[entry.dynamic_addr]=1;
            if(entry.bcr[7:6]==2'b01) secondary_present=1;
          end else begin
            if(!entry.static_addr || entry.bcr!=0) return 0;
            legacy_addresses[entry.static_addr]=1;
          end
        end
        candidate.push_back(entry);
      end
      if(!secondary_present || (active_addresses & legacy_addresses) ||
         (advertised_groups & static_addresses)) return 0;
      clear();
      devices=candidate; target_addresses=targets; group_addresses=advertised_groups;
      return 1;
    endfunction

    function bit accept_group(input payload_t bytes);
      group_t entry;
      if(bytes.size()<3 || bytes[0][0] || bytes.size()!=3+int'(bytes[2])) return 0;
      entry='0;
      entry.addr=bytes[0][7:1];
      entry.descriptor=bytes[1];
      if(!group_addresses[entry.addr]) return 0;
      for(int i=3;i<bytes.size();i++) begin
        address_t addr;
        addr=bytes[i][7:1];
        if(bytes[i][0] || !target_addresses[addr] || entry.members[addr]) return 0;
        entry.members[addr]=1;
      end
      groups[entry.addr]=entry;
      return 1;
    endfunction

    // An existing group can receive a new DEFGRPA without a new DEFTGTS.
    function void membership_added(input address_t addr);
      if(group_addresses[addr]) groups.delete(addr);
      else clear();
    endfunction

    function void membership_reset(input address_t addr);
      if(group_addresses[addr]) clear();
      else foreach(groups[g])
        if(groups[g].members[addr]) groups.delete(g);
    endfunction

    // Rebuild the roster under the new sender, retaining group descriptors.
    function bit for_controller(input address_t new_controller,output device_list_t roster,
                                output group_list_t definitions);
      device_t promoted,former;
      int new_index;
      roster.delete(); definitions.delete();
      if(!complete() || !valid_dynamic(new_controller)) return 0;
      new_index=-1;
      foreach(devices[i])
        if(devices[i].dynamic_addr==new_controller && devices[i].dcr!=8'hff &&
           devices[i].bcr[7:6]==2'b01) new_index=i;
      if(new_index<0) return 0;
      promoted=devices[new_index]; promoted.static_addr=7'h7e;
      roster.push_back(promoted);
      if(new_index!=0) begin
        former=devices[0];
        former.static_addr=0;
        roster.push_back(former);
      end
      foreach(devices[i]) if(i!=0 && i!=new_index) roster.push_back(devices[i]);
      foreach(groups[g]) begin
        group_t entry;
        entry=groups[g];
        entry.members[new_controller]=0;
        definitions.push_back(entry);
      end
      return 1;
    endfunction

    function bit complete();
      return devices.size()!=0 && groups.num()==$countones(group_addresses);
    endfunction
  endclass

  typedef struct { octet_t opcode; payload_t data; } topology_frame_t;
  typedef topology_frame_t topology_frames_t[$];

  function automatic bit build_topology_frames(input device_list_t devices,input group_list_t groups,
      input bit group_updates_only,output topology_frames_t frames);
    topology_frame_t frame;
    topology candidate;
    bit [127:0] sent_groups;
    frames.delete();
    if(devices.size()>255 || (group_updates_only && !groups.size())) return 0;
    candidate=new();
    frame.data.push_back(octet_t'(devices.size()));
    foreach(devices[i]) begin
      frame.data.push_back({devices[i].dynamic_addr,1'b0});
      frame.data.push_back(devices[i].dcr);
      frame.data.push_back(devices[i].bcr);
      frame.data.push_back({devices[i].static_addr,1'b0});
    end
    if(!candidate.accept_targets(frame.data)) return 0;
    frame.opcode=DEFTGTS;
    if(!group_updates_only) frames.push_back(frame);
    foreach(groups[i]) begin
      frame.opcode=DEFGRPA;
      if(sent_groups[groups[i].addr]) return 0;
      sent_groups[groups[i].addr]=1;
      frame.data.delete();
      frame.data.push_back({groups[i].addr,1'b0});
      frame.data.push_back(groups[i].descriptor);
      frame.data.push_back(octet_t'($countones(groups[i].members)));
      for(int j=0;j<128;j++) if(groups[i].members[j]) frame.data.push_back({j[6:0],1'b0});
      if(!candidate.accept_group(frame.data)) return 0;
      frames.push_back(frame);
    end
    if(!group_updates_only && !candidate.complete()) return 0;
    return 1;
  endfunction
endpackage
