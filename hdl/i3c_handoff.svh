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
    tick(); scl=1; tick(); scl=0;
    stop_bus();
  end else event_tail('0,'0,0,0,observed,discarded,event_status);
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
     !overlap || activity_window<100us) return;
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
