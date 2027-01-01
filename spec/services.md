# I3C sequenced operations

Reserve unique legal addresses for discovery. Inspect p_identities for the actual participants. Use configured_ddr for ENDXFER followed by HDR-DDR and accept_event for bounded event payloads.

## Example inside a UVM task

```systemverilog
i3c_assign_addresses_seq s = new();
s.command.p_addresses='{7'h22,7'h23};
s.start(agent.sequencer);
```

[Service commands](../uvm/i3c_services.svh)

| Sequence | Inputs | In/out | Outputs |
|---|---|---|---|
| i3c_ccc_write_seq | p_cmd, p_dest, p_payload | — | p_ack |
| i3c_assign_addresses_seq | p_addresses | — | p_identities |
| i3c_accept_event_seq | p_accept, p_max_bytes | — | p_header, p_payload |
| i3c_discover_hdr_seq | p_address | — | p_supported |
| i3c_managed_ddr_seq | p_opcode, p_address | p_data | p_status |
| i3c_flow_ddr_seq | p_opcode, p_address, p_write_ack, p_early, p_crc_after_stop, p_max_read | p_data | p_transferred, p_status |
| i3c_endxfer_seq | p_broadcast, p_rd, p_address, p_subcommand | p_value | p_ok |
| i3c_set_endxfer_seq | p_broadcast, p_address, p_setting | — | p_ok |
| i3c_configured_ddr_seq | p_opcode, p_address, p_setting, p_write_ack, p_early, p_max_read | p_words | p_count, p_status |

## Dependent operations

Queue distinct i3c_item instances or the corresponding command classes (replace the final _seq with _cmd) in i3c_chain_seq.requests. The sequence locks the sequencer, clones each request and stores the completed copy in results. Override prepare_step to consume earlier results before sending the next request. first_error is zero based and defaults to −1. Set stop_on_error to zero to continue after a device error. Reset or watchdog abort always stops the chain.

Each service uses the existing active driver's hooks and watchdog. Configure all arguments explicitly. Use command.completion and command.status first. Output and in/out arguments may be stale after cancellation. Inspect protocol fields for device outcomes. Sequencer ownership does not imply a continuous chip select or a bus lock.


Runtime qualification remains deferred.


## Device discovery

[Handle multiple ENTDAA targets, directed address changes and identity reads](discovery.md).

## Target events

See [queued IBI, Hot-Join and early read termination](events.md).

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](arbitration.md).

## Incremental discovery

See [Hot-Join and discovery](join_discovery.md) for event arbitration, bounded assignment and partial reservations.

## Dynamic address changes

See [address remapping](remap.md) for SETNEWDA permutations, temporary slots and identity confirmation after each move.

## Shared register target

See [private SDR and mapped HDR-DDR registers](shared_registers.md) for cross-mode transfers, byte order and write protection.

## Controller pointer transfers

See [controller API and sequence](pointer_controller.md) for pointer byte order, write handling and repeated START reads.

## Passive inventory

See [Track dynamic addresses and identity confirmation from passive I3C traffic](passive_inventory.md). Runtime qualification remains NOT_RUN.

## Grouped identity reads

See [Collect I3C identities through multi-target directed CCC reads](identity_group.md). Runtime qualification remains NOT_RUN.

## Mixed SDR message lists

See [Schedule pointer and direct I3C SDR messages with one deadline](sdr_train.md). Runtime qualification remains NOT_RUN.

## Target event control

See [Control queued I3C interrupt and Hot Join events with ENEC and DISEC](event_control.md). Runtime qualification remains NOT_RUN.

## SDR target NACK continuation

See [Continue I3C SDR lists after a private address NACK](sdr_nack.md). Runtime qualification remains NOT_RUN.

## GETSTATUS Format 1

See [Implement direct I3C GETSTATUS Format 1 on controller and target](get_status.md). Runtime qualification remains NOT_RUN.

## I3C transfer length CCCs

See [Implement I3C read write and IBI length controls](length_cccs.md). Runtime qualification remains NOT_RUN.

## RSTACT and Target Reset Pattern

See [Implement I3C RSTACT and Target Reset Pattern](target_reset.md). Runtime qualification remains NOT_RUN.

## Group addresses and multicast writes

See [Implement I3C group addressing and multicast writes](group_addressing.md). Runtime qualification remains NOT_RUN.

## Passive group and reset inventory

See [Track I3C group addressing and target reset on the passive bus](passive_group_reset.md). Runtime qualification remains NOT_RUN.

## Secondary controller topology

See [Exchange I3C target and group topology with secondary controllers](secondary_topology.md). Runtime qualification remains NOT_RUN.

## Controller role negotiation

See [Model I3C controller role requests and GETACCCR offers](controller_role.md). Runtime qualification remains NOT_RUN.

## Shared controller handoff

See [Hand off resolved I3C controller pins and recover through CE3](shared_handoff.md). Runtime qualification remains NOT_RUN.

## Prepared controller handoff

See [Negotiate I3C secondary readiness and controller handoff delay](handoff_preparation.md). Runtime qualification remains NOT_RUN.

## Automatic controller pass-back

See [Return borrowed I3C controller role to the prior owner](controller_pass_back.md). Runtime qualification remains NOT_RUN.

## HDR-BT group lane configuration

See [Configure and read back I3C HDR-BT group formats through MLANE](group_mlane.md). Runtime qualification remains NOT_RUN.

## HDR-BT block codec

See [Encode and decode I3C HDR-BT blocks across negotiated lanes](hdr_bt_blocks.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT writes

See [Drive I3C HDR-BT writes from mode entry through target CRC acknowledgement](hdr_bt_write.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT reads

See [Read I3C HDR-BT payloads with controller clocks and CRC verification](hdr_bt_read.md). Runtime qualification remains NOT_RUN.

## HDR-BT restart chains

See [Chain I3C HDR-BT reads and writes through HDR Restart](hdr_bt_chain.md). Runtime qualification remains NOT_RUN.

## HDR-BT target-driven SCL

See [HDR-BT reads with target-driven SCL](hdr_bt_target_clock.md). Runtime qualification remains NOT_RUN.

## HDR-BT Common Command Codes

See [HDR-BT Common Command Codes](hdr_bt_ccc.md). Runtime qualification remains NOT_RUN.

## HDR-BT event and read-limit commands

See [HDR-BT event and read-limit commands](hdr_bt_event_limits.md). Runtime qualification remains NOT_RUN.

## Group membership in HDR-BT

See [Group membership in HDR-BT](hdr_bt_groups.md). Runtime qualification remains NOT_RUN.

## HDR-BT target information queries

See [HDR-BT target information queries](hdr_bt_queries.md). Runtime qualification remains NOT_RUN.

## SDR bus context announcements

See [SDR bus context announcements](bus_context.md). Runtime qualification remains NOT_RUN.

## HDR-BT MLANE queries

See [HDR-BT MLANE queries](hdr_bt_mlane_get.md). Runtime qualification remains NOT_RUN.

## HDR-BT topology announcements

See [HDR-BT topology announcements](hdr_bt_topology.md). Runtime qualification remains NOT_RUN.

## HDR-BT reset action reads

See [Read I3C reset action and recovery timing in HDR-BT](hdr_bt_reset_reads.md). Runtime qualification remains NOT_RUN.

## SDR and HDR-BT exchange timing commands

See [I3C exchange timing commands in SDR and HDR-BT](exchange_timing_cccs.md). Runtime qualification remains NOT_RUN.
