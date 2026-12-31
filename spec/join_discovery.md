# Hot-Join and incremental discovery

Use i3c_join_discover_seq or the direct join_discover task on a single active controller. Keep the bus pulled up. Start target responders first. Give each unassigned target a distinct arbitration identity. No RSTDAA is sent. Existing assignments remain active.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic add_targets(i3c_agent agent);
    i3c_join_discover_seq s=new();
    s.command.p_candidates[47:32]='1;
    s.command.p_occupied[32]=1;
    s.command.p_allowed[32]=1; s.command.p_with_data[32]=1;
    s.command.p_wait_for_join=1; s.command.p_max_bytes=8;
    s.command.p_attempts=8; s.command.p_budget=50000;
    s.start(agent.sequencer);
    foreach(s.command.p_assigned[i])
      $display("DA %h PID/BCR/DCR %h",s.command.p_assigned[i],s.command.p_identities[i]);
  endtask
~~~

This example reserves address 20h and allows its IBI with data. Addresses 21h through 2Fh remain available. Populate occupied with every existing dynamic address, legacy device and static address still in use. Silent targets cannot be inferred. The service filters reserved codes and allocates legal candidates in ascending order. A legal IBI source seen during this call is removed from the pool even if its event is refused.

## Arbitration

With wait_for_join set, the controller services events until it accepts Hot-Join. Otherwise it begins arbitrating the broadcast header immediately. A competing event is completed on the observed header before another broadcast attempt. Multiple joins can be served by one ENTDAA. The attempts limit counts each event and each broadcast attempt, including the winning one. Allow at least two for a Hot-Join followed by discovery. The budget covers the entire call in reference clocks. Size the driver watchdog above it.

event_headers, event_lengths, event_codes and loss_bits are parallel queues. event_bytes concatenates the payloads. A loss bit of eight means a target started first. Codes follow [target events](events.md). A rejected or truncated IBI can precede successful discovery.

## Partial results

assigned and identities contain corresponding ACKed addresses and 64-bit PID/BCR/DCR values. reserved contains occupied, observed IBI sources and allocated addresses. The controller reserves a candidate before driving it and releases it on a definite NACK. A timeout or uncertain ACK can leave an extra reservation. Reconcile that address before reuse. After a physical reset rebuild the inventory. Use the returned reserved mask on a subsequent call with wait_for_join cleared to continue after pool exhaustion.

| Status | Meaning |
| --- | --- |
| 0 | Discovery read header NACK ended enumeration |
| 1 | Invalid budget or attempt count |
| 2 | Broadcast or address assignment NACK |
| 3 | Time budget exhausted |
| 4 | Unknown bits in an ACKed identity |
| 5 | Unresolved event or acknowledgement |
| 6 | Interface reset during service |
| 7 | Attempt limit reached before discovery |
| 8 | No candidate left, including exact pool fill |

The controller invalidates cached HDR capabilities and ENDXFER settings when assigning an address, on reset, and for address changes issued through ccc_write. Check UVM completion before consuming outputs. A driver abort can interrupt result publication. Functional qualification remains pending.

## Dynamic address changes

See [address remapping](remap.md) for SETNEWDA permutations, temporary slots and identity confirmation after each move.

## Target event control

See [Control queued I3C interrupt and Hot Join events with ENEC and DISEC](event_control.md). Runtime qualification remains NOT_RUN.
