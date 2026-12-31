# I3C address changes after incremental discovery

Use remap_dynamic or i3c_remap_dynamic_seq after [Hot-Join discovery](join_discovery.md) or a trusted inventory. The controller reuses the existing [directed identity and address commands](discovery.md). It does not issue RSTDAA. Keep the bus under one controller, drain competing events before starting and prevent new target requests during this directed sequence. Keep PID, BCR and DCR stable.

## Planning

Provide parallel original and desired dynamic address queues and one 64-bit PID/BCR/DCR identity per device. Both address lists must be individually unique and legal. The identities must be known and distinct. Populate occupied with every protected address including legacy or silent devices. The current dynamic addresses may already be set in occupied. Each original address must belong exclusively to its listed target and must be reusable once that target moves. No desired address may collide with a device outside this list.

A move to a free destination takes precedence. If the remaining moves form cycles, the controller selects the lowest legal spare in spares outside the initial inventory and final destinations. A single spare can handle successive cycles. For example, swapping 20h and 21h using 30h requires 20h to 30h, 21h to 20h and 30h to 21h. Without a usable spare the controller returns status 8 before any bus activity. An unchanged target needs no move.

Leave execute_plan clear to preview the complete owners and destinations queues. Each owner is an index into original, including moves out of a temporary address. Preview leaves current at the original addresses and completed at zero. Execution recomputes the plan from the supplied inventory.

## Execution and interruption

Before the first SETNEWDA, the controller reads every original identity using GETPID, GETBCR and GETDCR. It reserves each destination before issuing SETNEWDA and repeats all three directed reads at the new address. Only a confirmed identity releases the previous address. completed counts confirmed moves including temporary moves. current tracks the last confirmed addresses. Earlier moves persist on failure.

On normal return inspect reserved before making any allocation. A failed or interrupted move can leave both addresses reserved. The interface fields remap_reserved, remap_current, remap_completed and remap_uncertain retain progress even if the driver watchdog aborts the item. Inspect them before another execution overwrites the snapshot. If uncertain, reconcile both addresses against actual targets before resuming. Address-specific HDR capabilities and ENDXFER settings may require rediscovery. A reset invalidates the inventory. Restart discovery after reset.

| Status | Meaning |
|---|---|
| 0 | Preview complete or all requested addresses confirmed |
| 1 | Invalid plan, conflicting destination or missing execution budget |
| 2 | Directed or broadcast header NACK |
| 3 | Bus busy |
| 4 | Unknown or malformed identity response |
| 6 | Reset during execution |
| 8 | A cycle requires a free temporary address |
| 9 | Identity differs from the expected entry |
| 10 | Execution budget expired |

The budget covers all directed reads, moves and confirmations in reference cycles. Set the UVM watchdog above it. Check aborted before consuming command outputs.

## Example

Pass a completed discovery sequence and reserve addresses 30h through 37h as possible temporary slots. Confirm the inventory includes all external reservations before calling.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic swap_pair(i3c_agent agent,i3c_join_discover_seq scan);
    i3c_remap_dynamic_seq s=new();
    if(scan.command.aborted || !(scan.command.p_status inside {0,8}) ||
       scan.command.p_assigned.size()<2) return;
    s.command.p_original=scan.command.p_assigned;
    s.command.p_desired=scan.command.p_assigned;
    s.command.p_desired[0]=s.command.p_original[1];
    s.command.p_desired[1]=s.command.p_original[0];
    s.command.p_identities=scan.command.p_identities;
    s.command.p_occupied=scan.command.p_reserved;
    s.command.p_spares[55:48]='1;
    s.command.p_budget=50000;
    s.command.p_execute_plan=1;
    s.start(agent.sequencer);
    if(!s.command.aborted)
      $display("Status %0d confirmed moves %0d addresses %p",s.command.p_status,
               s.command.p_completed,s.command.p_current);
  endtask
~~~

Runtime qualification remains deferred.

## Passive inventory

See [Track dynamic addresses and identity confirmation from passive I3C traffic](passive_inventory.md). Runtime qualification remains NOT_RUN.

## Grouped identity reads

See [Collect I3C identities through multi-target directed CCC reads](identity_group.md). Runtime qualification remains NOT_RUN.
