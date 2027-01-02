// SPDX-License-Identifier: Apache-2.0

// Finish the START that either participant has already put on SDA.
task automatic assert_handoff_role(input time cas,output bit asserted_role);
  const octet_t proposed=8'hfc;
  logic [7:0] observed;
  logic [7:0] discarded[$];
  int unsigned event_status;
  bit won;
  sda_out=0; sda_oe=1;
  if(cas!=0) #(cas);
  scl=0;
  tick();
  asserted_role=observed_scl===0;
  if(!asserted_role) begin idle(); return; end
  won=1;
  for(int j=7;j>=0;j--) begin
    sda_oe=won && !proposed[j];
    tick(); scl=1; tick(); observed[j]=sda_in; scl=0;
    if(observed[j]!==proposed[j]) won=0;
  end
  sda_oe=0;
  if(won) begin
    logic ack_level;
    sample_sdr_header_ack(ack_level);
    if(ack_level!==0) finish_broadcast_nack(ack_level);
    else stop_bus();
  end else event_tail('0,'0,0,0,observed,discarded,event_status);
endtask

// Model loss of controller drive on an idle bus and track a successor's activity.
function automatic bit suspend_controller_for_dbr();
  if(rst_n!==1 || !shared_handoff || !controller_role_active || role_transition ||
     pass_back_armed || observed_scl!==1 || sda_in!==1) return 0;
  dbr_activity_seen=0;
  dbr_suspended=1;
  controller_role_active=0;
  scl_drive_enabled=0;
  od_pullup_enabled=0;
  return 1;
endfunction

function automatic bit resume_controller_after_dbr();
  if(rst_n!==1 || !dbr_suspended) return 0;
  dbr_suspended=0;
  if(dbr_activity_seen || observed_scl!==1 || sda_in!==1) return 0;
  scl=1;
  sda_oe=0;
  scl_drive_enabled=1;
  od_pullup_enabled=1;
  controller_role_active=1;
  return 1;
endfunction

// Probe a dead bus or observe a Target's SDA START request. The SCL output
// stays disconnected until the takeover deadline and final pin check.
task automatic recover_dead_bus(input bit observe_target_start,input time start_window,
    input topology prior_topology,output dbr_status_t status,output bit roster_adopted,
    input time tcas_max=50ms,input time takeover_delay=0);
  bit finished,start_seen,clock_response;
  status=DBR_BAD_ARGUMENT;
  roster_adopted=0;
  if(!shared_handoff || controller_role_active || scl_drive_enabled || role_transition ||
     pass_back_armed || dbr_suspended || !tcas_max || (observe_target_start && !start_window)) return;
  if(rst_n!==1) begin status=DBR_RESET; return; end
  role_transition=1;
  fork begin
    fork
      begin
        if(observe_target_start) begin
          fork begin
            fork
              begin
                do @(negedge sda_in); while(sda_in!==1'b0 || observed_scl!==1'b1);
                start_seen=1;
              end
              #(start_window);
            join_any
            disable fork;
          end join
          status=DBR_NO_START;
        end else if(observed_scl===1 && sda_in===1) begin
          sda_out=0;
          handoff_probe=1;
          sda_oe=1;
          #1ps;
          start_seen=sda_in===0;
          status=DBR_BUS_INVALID;
        end else status=DBR_BUS_INVALID;

        if(start_seen) begin
          fork begin
            fork
              begin
                wait(observed_scl!==1 || sda_in!==0);
                clock_response=1;
                status=observed_scl===0?DBR_CLOCKED:DBR_BUS_INVALID;
              end
              #(tcas_max);
            join_any
            disable fork;
          end join
          if(!clock_response) begin
            if(takeover_delay) begin
              fork begin
                fork
                  begin
                    wait(observed_scl!==1 || sda_in!==0);
                    clock_response=1;
                  end
                  #(takeover_delay);
                join_any
                disable fork;
              end join
            end
            status=DBR_LOST;
            if(!clock_response && observed_scl===1 && sda_in===0) begin
              bit asserted_role;
              sda_out=0;
              sda_oe=1;
              scl=0;
              scl_drive_enabled=1;
              od_pullup_enabled=1;
              handoff_probe=0;
              assert_handoff_role(0,asserted_role);
              if(asserted_role) begin
                controller_role_active=1;
                capabilities.delete();
                active_endxfer.delete();
                group_members.delete();
                roster_adopted=adopt_handoff_topology(prior_topology);
                status=DBR_TAKEN;
              end else status=DBR_BUS_INVALID;
            end
          end
        end
        finished=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!finished || rst_n!==1) begin
    reset_handoff_role();
    status=DBR_RESET;
  end else if(status!=DBR_TAKEN) begin
    scl_drive_enabled=0;
    od_pullup_enabled=0;
    idle();
  end
  handoff_probe=0;
  role_transition=0;
endtask

// The secondary arms this listener before the active controller sends GETACCCR.
task automatic await_controller_role(input time turnaround,lock_time,cas,
    input bit start_automatically,output int unsigned status);
  logic [63:0] original_offer;
  bit finished;
  status=1;
  if(!shared_handoff || scl_drive_enabled || controller_role_active || role_transition ||
     $isunknown(local_role_offer) || !turnaround || lock_time<=turnaround || !cas) return;
  if(rst_n!==1) begin status=6; return; end
  original_offer=local_role_offer;
  role_transition=1;
  fork begin
    fork
      begin
        wait(!$isunknown(local_role_offer) && local_role_offer!=original_offer);
        #(turnaround);
        if(observed_scl!==1 || sda_in!==1) status=5;
        else begin
          idle();
          scl_drive_enabled=1; od_pullup_enabled=1;
          #(lock_time-turnaround);
          if(!start_automatically) wait(sda_in===0 || observed_scl!==1);
          if(observed_scl!==1 || $isunknown(sda_in)) status=5;
          else begin
            bit asserted_role;
            assert_handoff_role(cas,asserted_role);
            controller_role_active=asserted_role;
            status=asserted_role?0:5;
          end
        end
        finished=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!finished || rst_n!==1) begin reset_handoff_role(); status=6; end
  else if(status) begin
    idle(); scl_drive_enabled=0; od_pullup_enabled=0;
  end
  role_transition=0;
endtask

// The previous controller populates this roster over DEFTGTS and DEFGRPA.
function automatic bit adopt_handoff_topology(input topology announced);
  device_list_t devices;
  group_t entry;
  if(!shared_handoff || !controller_role_active || rst_n!==1 ||
     announced==null || !announced.complete() || !announced.snapshot(devices)) return 0;
  capabilities.delete(); active_endxfer.delete(); group_members.delete();
  foreach(devices[i])
    if(devices[i].dcr==8'hff && announced.lookup_group(devices[i].dynamic_addr,entry) &&
       entry.members) group_members[entry.addr]=entry.members;
  return 1;
endfunction

task automatic handoff_controller_role(input bit [6:0] candidate,input int unsigned offer_budget,
    input time overlap,activity_window,output logic [7:0] reply,output int unsigned status);
  bit finished,observed_start;
  status=1; reply='x;
  if(!shared_handoff || !controller_role_active || role_transition ||
     (pass_back_armed && !borrowed_role_done) || !overlap || activity_window<100us) return;
  if(rst_n!==1) begin status=6; return; end
  role_transition=1;
  offer_controller_role(candidate,1,offer_budget,reply,status,1);
  if(status) begin role_transition=0; return; end
  fork begin
    fork
      begin
        // Retain the high drive and pull-up while the new controller enables its own.
        #(overlap);
        controller_role_active=0;
        scl_drive_enabled=0; od_pullup_enabled=0;
        fork begin
          fork
            begin wait(observed_scl===0); observed_start=1; end
            #(activity_window);
          join_any
          disable fork;
        end join
        if(observed_start || observed_scl===0) status=0;
        else if(observed_scl!==1 || $isunknown(sda_in)) status=5;
        else begin
          // CE3: generate only SDA START, then let the new controller clock it.
          handoff_probe=1; od_pullup_enabled=1; sda_out=0; sda_oe=1;
          fork begin
            fork
              begin wait(observed_scl===0); observed_start=1; end
              #(activity_window);
            join_any
            disable fork;
          end join
          if(observed_start || observed_scl===0) begin
            handoff_probe=0; od_pullup_enabled=0; sda_oe=0;
            status=0;
          end else if(observed_scl!==1 || sda_in!==0) begin
            handoff_probe=0; od_pullup_enabled=0; sda_oe=0;
            status=5;
          end else begin
            // Keep SDA Low, reclaim SCL and finish the pending header.
            bit asserted_role;
            scl_drive_enabled=1; handoff_probe=0;
            assert_handoff_role(0,asserted_role);
            controller_role_active=asserted_role;
            if(!asserted_role) begin scl_drive_enabled=0; od_pullup_enabled=0; end
            status=asserted_role?10:5;
          end
        end
        finished=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!finished || rst_n!==1) begin reset_handoff_role(); status=6; end
  role_transition=0;
endtask

// Keep group membership and reset only the negotiated lane configurations.
task automatic inspect_handoff_lanes(input address_t target,input bit group_capable,
    input group_list_t groups,output bit needs_reset,output int unsigned status);
  octet_t format;
  needs_reset=0;
  read_hdr_bt_format(target,format,status);
  if(status) return;
  needs_reset=format!=0;
  if(group_capable) begin
    bit separate;
    int unsigned assigned_count;
    read_group_ml_capability(target,separate,assigned_count,status);
    if(status || !separate) return;
    begin
      ml_group_formats_t configs;
      int unsigned slots;
      bit [127:0] expected,reported;
      foreach(groups[i]) if(groups[i].members[target]) expected[groups[i].addr]=1;
      read_group_ml_report(target,configs,slots,status);
      if(status) return;
      foreach(configs[i]) begin
        reported[configs[i].addr]=1;
        if(configs[i].format!=0) needs_reset=1;
      end
      if(reported!=expected || assigned_count!=$countones(expected)) status=16;
    end
  end
endtask

task automatic prepare_handoff_single_lane(input address_t candidate,
    input device_list_t devices,input group_list_t groups,inout handoff_profile_t profile,
    output int unsigned status);
  bit [127:0] participants,group_capable;
  topology_frames_t frames;
  bit member_found,reset_needed;
  status=1;
  if(!build_topology_frames(devices,groups,0,frames)) return;
  foreach(devices[i])
    if(i && devices[i].dynamic_addr==candidate && devices[i].dcr!=8'hff &&
       devices[i].bcr[7:6]==2'b01) member_found=1;
  if(!member_found) return;
  status=0;
  foreach(devices[i]) begin
    address_t target;
    logic [7:0] caps[$];
    bit target_needs_reset;
    target=devices[i].dynamic_addr;
    if(!i || !target || devices[i].dcr==8'hff || !devices[i].bcr[5]) continue;
    ccc_read_bytes(GETCAPS,target,2,4,caps,status,0,0,1);
    if(status) return;
    if(caps.size()<3 || !caps[2][0]) continue;
    if(!caps[0][3]) begin status=15; return; end
    participants[target]=1;
    group_capable[target]=|caps[1][5:4];
    inspect_handoff_lanes(target,group_capable[target],groups,target_needs_reset,status);
    if(status) return;
    reset_needed|=target_needs_reset;
  end
  if(reset_needed) begin
    reset_hdr_bt_lanes(1,7'h7e,status);
    if(status) return;
    profile.lane_reset_sent=1;
    for(int i=0;i<128;i++) if(participants[i]) begin
      bit still_multilane;
      inspect_handoff_lanes(i[6:0],group_capable[i],groups,still_multilane,status);
      if(status) return;
      if(still_multilane) begin status=16; return; end
    end
  end
  profile.single_lane_confirmed=1;
endtask

// Read capabilities from the bus and poll state only when advertised.
task automatic prepare_controller_handoff(input bit [6:0] candidate,
    input device_list_t devices,input group_list_t groups,
    input int unsigned readiness_attempts,input time poll_interval,
    output handoff_profile_t profile,output time activity_window,output int unsigned status);
  logic [7:0] bytes_q[$];
  logic [15:0] target_status;
  int unsigned announced;
  bit ack,refreshed;
  profile='0; activity_window=100us; status=1;
  if(!legal_da(candidate) || group_members.exists(candidate) ||
     !readiness_attempts || (shared_handoff && !controller_role_active)) return;
  if(rst_n!==1) begin status=6; return; end
  get_status(candidate,target_status,status);
  if(status) return;
  if(target_status[7:6]==2'b11) begin status=12; return; end

  ccc_read_bytes(GETCAPS,candidate,2,4,bytes_q,status,0,0,1);
  if(status && status!=2) return;
  if(!status && bytes_q.size()>=3 && bytes_q[2][3]) begin
    ccc_read_bytes(GETCAPS,candidate,1,2,bytes_q,status,1,ROLE_SELECTOR,1);
    if(status && status!=2) return;
    if(!status) begin
      profile.capabilities_valid=1;
      profile.crcaps1=bytes_q[0];
      if(bytes_q.size()==2) begin
        profile.capabilities2_valid=1;
        profile.crcaps2=bytes_q[1];
      end
    end
  end

  ccc_read_bytes(GETMXDS,candidate,2,5,bytes_q,status,0,0,1,null,0,(32'd1<<2)|(32'd1<<5));
  if(status && status!=2) return;
  if(!status && !(bytes_q.size() inside {2,5})) begin status=5; return; end
  if(!status && bytes_q[0][3]) begin
    ccc_read_bytes(GETMXDS,candidate,1,1,bytes_q,status,1,ROLE_SELECTOR,1);
    if(status && status!=2) return;
    if(!status) begin
      time requested;
      profile.delay_valid=1;
      profile.crhdly=bytes_q[0];
      requested=activity_interval(profile.crhdly[1:0]);
      if(requested>activity_window) activity_window=requested;
      if(profile.crhdly[2]) begin
        octet_t command;
        command=8'h02+{6'b0,profile.crhdly[1:0]};
        retry_header(8'hfc,4,ack);
        if(!ack) begin status=11; return; end
        for(int j=7;j>=0;j--) sdr(command[j],1);
        sdr(~^command,1);
        stop_bus();
      end
    end
  end

  status=0;
  if(devices.size() && !(profile.capabilities_valid && profile.crcaps1[2])) begin
    prepare_handoff_single_lane(candidate,devices,groups,profile,status);
    if(status) return;
  end
  if(!profile.capabilities2_valid || !(|profile.crcaps2[3:2])) return;
  for(int i=0;i<readiness_attempts;i++) begin
    ccc_read_bytes(GETSTATUS,candidate,2,2,bytes_q,status,1,ROLE_SELECTOR,1);
    if(status) return;
    profile.precr_valid=1; profile.precr={bytes_q[0],bytes_q[1]};
    if(profile.precr[0] && !refreshed) begin
      if(!devices.size()) begin status=13; return; end
      announce_topology(devices,groups,announced,status);
      if(status) return;
      refreshed=1;
    end else if(!profile.precr[1:0]) return;
    if(i+1<readiness_attempts && poll_interval) #(poll_interval);
  end
  status=13;
endtask

task automatic prepare_and_handoff_controller_role(input bit [6:0] candidate,
    input device_list_t devices,input group_list_t groups,input int unsigned readiness_attempts,
    input time poll_interval,input int unsigned offer_budget,input time overlap,
    output handoff_profile_t profile,output logic [7:0] reply,output int unsigned status);
  time window;
  bit finished;
  status=1; profile='0; reply='x;
  if(!shared_handoff || !controller_role_active || role_transition ||
     (pass_back_armed && !borrowed_role_done)) return;
  if(rst_n!==1) begin status=6; return; end
  fork begin
    fork
      begin
        prepare_controller_handoff(candidate,devices,groups,readiness_attempts,poll_interval,
                                   profile,window,status);
        if(!status) handoff_controller_role(candidate,offer_budget,overlap,window,reply,status);
        finished=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!finished || rst_n!==1) begin reset_handoff_role(); status=6; end
endtask

// Called after the borrowed controller has restored any temporary bus settings.
function automatic bit complete_borrowed_role(input topology current_topology=null);
  if(!pass_back_armed || !borrowed_role_work_active || !controller_role_active ||
     borrowed_role_done || rst_n!==1) return 0;
  if(current_topology!=null && !current_topology.complete()) return 0;
  updated_return_topology=current_topology;
  borrowed_role_done=1;
  return 1;
endfunction

task automatic borrow_controller_role(input address_t local_addr,input topology received_topology,
    input time turnaround,lock_time,cas,overlap,poll_interval,
    input int unsigned readiness_attempts,offer_budget,return_attempts,
    output int unsigned status);
  device_list_t roster,received_devices;
  group_list_t groups;
  topology return_topology;
  address_t former;
  handoff_profile_t profile;
  logic [7:0] reply;
  bit finished,roster_valid;
  status=1;
  if(!shared_handoff || pass_back_armed || controller_role_active ||
     !valid_dynamic(local_addr) || received_topology==null || !overlap ||
     turnaround>=overlap || overlap>=lock_time || !cas || !readiness_attempts ||
     !offer_budget || !return_attempts) return;
  if(rst_n!==1) begin status=6; return; end
  pass_back_armed=1; borrowed_role_done=0; updated_return_topology=null;
  fork begin
    fork
      begin
        await_controller_role(turnaround,lock_time,cas,1,status);
        if(!status) begin
          // Snapshot the former controller before the work can refresh the roster.
          roster_valid=received_topology.snapshot(received_devices);
          if(roster_valid) begin
            former=received_devices[0].dynamic_addr;
            roster_valid=former!=local_addr && received_devices[0].bcr[7:6]==2'b01 &&
                         received_topology.for_controller(local_addr,roster,groups);
          end
          if(!roster_valid) status=14;
          else begin
            void'(adopt_handoff_topology(received_topology));
            borrowed_role_work_active=1;
            wait(borrowed_role_done || !controller_role_active);
            borrowed_role_work_active=0;
            if(!controller_role_active) status=14;
            else begin
              return_topology=updated_return_topology;
              if(return_topology!=null &&
                 !return_topology.for_controller(local_addr,roster,groups)) status=14;
              if(!status) repeat(return_attempts) begin
                prepare_and_handoff_controller_role(former,roster,groups,readiness_attempts,
                                                    poll_interval,offer_budget,overlap,
                                                    profile,reply,status);
                if(!status || !controller_role_active || status inside {1,6,14}) break;
                if(poll_interval) #(poll_interval);
              end
            end
          end
        end
        finished=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!finished || rst_n!==1) begin reset_handoff_role(); status=6; end
  pass_back_armed=0; borrowed_role_work_active=0;
  borrowed_role_done=0; updated_return_topology=null;
endtask
