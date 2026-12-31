# Multi-target identity reads

Use identity_group on i3c_if or i3c_identity_group_seq after discovery. Supply distinct legal dynamic addresses. A single sequencer grant covers three CCC transactions. GETPID addresses all candidates in list order using repeated STARTs. After STOP the controller repeats the process for GETBCR and then GETDCR, omitting targets that previously NACKed. Keep target identities and addresses stable and exclude competing requests during the group.

The responder retains these three CCCs while other targets are selected and clears the context on STOP or a fresh broadcast. Enable [passive inventory tracking](passive_inventory.md) to follow the same target headers independently. Address changes continue to use individual directed commands.

* identities[i] is PID in bits 63 through 16 followed by BCR and DCR. Unread bits remain unknown. completed counts complete known identities. Check codes[i] before using a result.
* Code 0 means complete, 2 means target NACK, 4 indicates unknown identity data or incorrect T-bit termination, 5 indicates an unknown acknowledgement level and 6 means incomplete. With skip_nack set a target NACK leaves overall status 2 even when other targets finish. Other bus errors end the group.
* Invalid addresses or duplicates return status 1 before driving. An initially busy bus returns 3. A broadcast header failure stops all remaining work and is recorded in overall status. Discard task outputs after an outer watchdog or reset abort.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic example(i3c_agent agent);
    i3c_identity_group_seq s=new();
    s.command.p_targets='{7'h20,7'h21,7'h22};
    s.command.p_skip_nack=1;
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## GETSTATUS Format 1

See [Implement direct I3C GETSTATUS Format 1 on controller and target](get_status.md). Runtime qualification remains NOT_RUN.
