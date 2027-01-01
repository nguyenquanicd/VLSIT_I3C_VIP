# I3C target discovery

For a known roster of eligible I²C static-address targets, see [SETAASA broadcast assignment](setaasa.md).

Connect each target to the same resolved SDA with a pull-up. Configure a distinct 48-bit pid, bcr and dcr on each responder before START. Set static_addr for targets using SETDASA. A bus reset clears dynamic assignments. RSTDAA (06h) also clears them.

* daa_discover sends ENTDAA with an ordered pool and a bitmap of unavailable addresses. Exclude existing dynamic assignments, legacy devices and static addresses still in use. Only unassigned targets participate. Arbitration losers release SDA and can rejoin the following round. Identical 64-bit streams cannot be distinguished electrically.
* identities[i] contains PID, BCR and DCR in descending bit order for the ACKed addresses[i]. Keep this prefix even on failure. Status 0 means a discovery header was NACKed after ENTDAA. Status 8 means the entire pool was consumed. Supply more free addresses to continue. The legacy assign_addresses omits status.
* set_dynamic(from_static,dest,new_addr,occupied,status) selects SETDASA (87h) or SETNEWDA (88h). Status 0 reports header acknowledgments. The payload has no target ACK. Use ccc_identity at the new address to obtain the actual identity over GETPID, GETBCR and GETDCR. These commands take priority over queued read replies.
* Other results are 1 for invalid input, 2 for NACK, 3 for a busy bus and 4 for unknown identity data or an unexpected read length. During ENTDAA status 5 indicates an unresolved ACK. Direct calls require exclusive controller ownership and an external time limit.
* The passive monitor stores eight consecutive identity bytes followed by the address with its parity bit in words. The only ninth entry for this payload is the raw address ACK level. A missing identity or address after an acknowledged DAA header marks the segment malformed.

See [Zephyr CCC address format](https://software-dl.ti.com/zephyr-sdk/esd/MSPM0/01_00_00_02/exports/zephyr/doxygen/html/structi3c__ccc__address.html).

## Example

~~~systemverilog
task automatic enumerate_bus(virtual i3c_if bus);
  bit [6:0] pool[$]='{7'h20,7'h21,7'h22};
  logic [63:0] ids[$],identity;
  int unsigned status;
  bus.daa_discover(pool,'0,ids,status);
  if(status==8) $display("Pool full, other targets may remain");
  if(status inside {0,8}) foreach(ids[i]) begin
    bus.ccc_identity(pool[i],identity,status);
    if(status) return;
    $display("DA %h identity %h",pool[i],identity);
  end
endtask
~~~

UVM sequences include i3c_daa_discover_seq, i3c_set_dynamic_seq, i3c_ccc_identity_seq. Runtime qualification is pending.

## Incremental discovery

See [Hot-Join and discovery](join_discovery.md) for event arbitration, bounded assignment and partial reservations.

## Dynamic address changes

See [address remapping](remap.md) for SETNEWDA permutations, temporary slots and identity confirmation after each move.

## Passive inventory

See [Track dynamic addresses and identity confirmation from passive I3C traffic](passive_inventory.md). Runtime qualification remains NOT_RUN.

## Grouped identity reads

See [Collect I3C identities through multi-target directed CCC reads](identity_group.md). Runtime qualification remains NOT_RUN.
