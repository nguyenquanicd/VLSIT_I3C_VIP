# Automatic I3C controller pass-back

Use the resolved shared-pin interface and connect local_pass_back_armed on the local responder to pass_back_armed on the same device's controller interface. Arm borrow_controller_role before the active controller discovers capabilities or sends topology. While armed, the local secondary advertises CRCAP2 bit 1. It accepts the offer after receiving a complete roster that identifies the former controller and lists the borrower as a controller-capable secondary. The lender must retain its own dynamic address and be ready to accept a return offer. The [MIPI I3C Basic CRCAP2 definition](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=224) defines the pass-back capability.

After taking over, the borrower remembers the former controller address from the first DEFTGTS entry and imports the advertised group membership. Run the workload while borrowed_role_work_active is set. Restore any temporary bus policies before signaling complete_borrowed_role. For unchanged topology the borrower reuses the original roster, rewrites its active-controller entry, and carries the group descriptors forward. If the workload changed devices or groups, pass an updated complete topology to complete_borrowed_role.

The borrower then automatically prepares and offers the role to the remembered controller through GETACCCR and the shared-pin handoff. Keep the original controller's receive side armed with await_controller_role. The service can retry a configured number of times while the borrower still owns the bus. A successful return reports status 0. Status 14 indicates unusable return topology or ownership lost during the workload. Exhausted retries report the last preparation or handoff status. If CE3 regained the bus for the borrower and no further retries are configured, the caller can still inspect controller_role_active. Reset cancels the sequence and restores initial ownership.

The workload chooses when it has finished and supplies any topology changes. With resolved HDR-BT lanes connected, it can use group transfers while it holds the Controller role. Managed pass-back uses [handoff lane preparation](handoff_lanes.md) to return dynamic and group formats to single-lane compatibility when the lender lacks Multi-Lane support. The workload still restores its own temporary application policy.

~~~systemverilog

  import i3c_topology_pkg::*;
  logic clk,rst_n,scl,sda;
  i3c_if lender(clk,rst_n), borrower(clk,rst_n);
  wire target_out,target_oe;
  i3c_responder_if borrower_target(clk,rst_n,scl,sda,target_out,target_oe);
  assign borrower_target.local_pass_back_armed=borrower.pass_back_armed;

  // Both endpoints use the resolved-pins wiring from the shared handoff example.
  task automatic run_borrower(output int unsigned status);
    borrower.borrow_controller_role(7'h10,borrower_target.advertised_topology,
                                    32ns,1us,40ns,100ns,10us,6,2048,3,status);
  endtask

  task automatic run_lender(input device_list_t devices,input group_list_t groups,
                             output int unsigned status);
    handoff_profile_t profile;
    logic [7:0] reply;
    int unsigned frames;
    wait(borrower.pass_back_armed);
    lender.announce_topology(devices,groups,frames,status);
    if(status) return;
    lender.prepare_and_handoff_controller_role(7'h10,devices,groups,6,10us,
                                                2048,100ns,profile,reply,status);
    if(!status) lender.await_controller_role(32ns,1us,40ns,1,status);
  endtask

  task automatic finish_borrowed_work();
    wait(borrower.borrowed_role_work_active);
    // Run the controller workload and restore temporary settings here.
    if(!borrower.complete_borrowed_role()) $error("Pass-back signal rejected");
  endtask

~~~


Runtime qualification remains NOT_RUN.
