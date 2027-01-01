# I3C · ENDXFER configuration with bounded HDR-DDR flow control

## Usage

Use set_endxfer for directed or broadcast setup. It sends the setting with defining byte F7, applies with AA and reads back from the specified address. configured_ddr caches successful directed settings and calls flow_ddr. Status 8 indicates setup failure. Delete active_endxfer and capabilities on address changes or target reset. See the [MIPI ENDXFER FAQ](https://www.mipi.org/resources/I3C-frequently-asked-questions).

## Integration

Use settings and write ACK flags supported by the target. Broadcast affects all participating targets. The addressed target provides readback.

Use sim/i3c_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/i3c_block.svh](../hdl/i3c_block.svh)

See [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — MIPI I3C Basic 1.2, HDR-DDR, Hot-Join and IBI. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## I3C target capability, ENDXFER and HDR-DDR responses

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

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

## HDR-BT bus context announcements

See [HDR-BT bus context announcements](bus_context.md#hdr-bt-broadcast-context). Runtime qualification remains NOT_RUN.

## HDR-BT reset action reads

See [Read I3C reset action and recovery timing in HDR-BT](hdr_bt_reset_reads.md). Runtime qualification remains NOT_RUN.

## SDR and HDR-BT exchange timing commands

See [I3C exchange timing commands in SDR and HDR-BT](exchange_timing_cccs.md). Runtime qualification remains NOT_RUN.
