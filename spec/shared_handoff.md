# I3C Basic shared controller pins and CE3 recovery

See [Dead Bus Recovery](dead_bus_recovery.md) for takeover after an unanswered START request.

Configure controller-capable devices with exactly one initial controller and a common reset. Use resolved SCL and SDA and connect each controller interface to its local target personality. Use the controller SCL drive enable and shared SDA enable for the physical drivers. Connect the target's committed GETACCCR count to local_role_offer and the local SCL drive enable to local_controller_drives. With share_with_controller enabled, target services pause while the same device drives SCL. After initialization, use retain_controller_address on the initial primary's target personality if the former primary should answer at a retained dynamic address. The other device uses normal dynamic address assignment.

Arm await_controller_role before sending the offer with handoff_controller_role. The new controller enables high SCL drive and its pull-up after the configured turnaround. The old controller releases both after overlap. Use turnaround < overlap < lock_time and choose timing from the pure-bus or mixed-bus requirements and the configured clock. The former controller returns after observing the successor pull SCL low. The new controller returns after the initial arbitrable header and STOP. Schedule ordinary transfers only after controller_role_active is true on that endpoint, and serialize controller services during handoff. The monitor reads resolved SCL in this profile. See [MIPI I3C Basic v1.2 Section 6.5.3.2](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=364).

With automatic start disabled, the new controller waits for SDA low and then clocks that START. If the old controller sees no SCL falling edge within the activity window, it pulls SDA low and waits a second window for the successor to clock it. Set the window to at least 100 us and extend it to the negotiated activity time where applicable. When there is no successor drive, the former controller reclaims SCL and finishes the arbitrable header. This reports status 10. Status 0 reports observed takeover. Status 5 reports a bad or unresolved bus state, and status 6 reports reset. GETACCCR failures before relinquishing the bus return the status from the negotiation service. The assertion header NACKs a competing target event so ordinary event service can handle the next request. See [MIPI I3C Basic v1.2 Section 4.3.8.2.4](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=170).

After the new endpoint takes over, use adopt_handoff_topology with a complete roster captured before handoff to seed its group membership cache. Other private transfers use the ordinary active-controller API. The digital model exposes the pull-up enable for bus resolution. It does not characterize analog thresholds, keeper behavior or flight times. The prepared handoff service can read the successor activity interval and use it for both CE3 windows.

~~~systemverilog

  logic clk,rst_n;
  tri scl,sda;
  wire a_out,a_oe,b_out,b_oe;
  i3c_if a(clk,rst_n), b(clk,rst_n);
  i3c_responder_if a_target(clk,rst_n,scl,sda,a_out,a_oe);
  i3c_responder_if b_target(clk,rst_n,scl,sda,b_out,b_oe);
  pullup (weak1) (scl);
  pullup (weak1) (sda);
  assign scl=a.scl_drive_enabled?a.scl:1'bz;
  assign scl=b.scl_drive_enabled?b.scl:1'bz;
  assign (pull1,highz0) sda=a.od_pullup_enabled?1'b1:1'bz;
  assign (pull1,highz0) sda=b.od_pullup_enabled?1'b1:1'bz;
  assign sda=a.shared_sda_oe?a.sda_out:1'bz;
  assign sda=b.shared_sda_oe?b.sda_out:1'bz;
  assign sda=a_oe && !a.scl_drive_enabled?a_out:1'bz;
  assign sda=b_oe && !b.scl_drive_enabled?b_out:1'bz;
  assign a.sda_in=sda, b.sda_in=sda;
  assign a.scl_bus_in=scl, b.scl_bus_in=scl;
  assign a.local_role_offer=a_target.role_offers_committed;
  assign b.local_role_offer=b_target.role_offers_committed;
  assign a_target.local_controller_drives=a.scl_drive_enabled;
  assign b_target.local_controller_drives=b.scl_drive_enabled;

  task automatic configure_pair();
    a.configure_shared_controller(1);
    b.configure_shared_controller(0);
    a_target.share_with_controller=1;
    b_target.share_with_controller=1;
    a_target.bcr[7:6]=2'b01;
    b_target.bcr[7:6]=2'b01;
    b_target.role_ready=1;
  endtask

  // After serving both local targets and assigning 10h to b_target over I3C.
  task automatic pass_to_b(input bit start_automatically,
                           output int unsigned former_status,new_status);
    logic [7:0] response;
    fork
      b.await_controller_role(32ns,1us,40ns,start_automatically,new_status);
      a.handoff_controller_role(7'h10,2048,100ns,100us,response,former_status);
    join
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Prepared controller handoff

See [Negotiate I3C secondary readiness and controller handoff delay](handoff_preparation.md). Runtime qualification remains NOT_RUN.

## Automatic controller pass-back

See [Return borrowed I3C controller role to the prior owner](controller_pass_back.md). Runtime qualification remains NOT_RUN.
