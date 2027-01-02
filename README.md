# I3C · i3c_vip

**Development preview · NOT_RUN · no approved gates**

SDR private multi-byte writes, assigned-address reads with T-bit termination, broadcast write CCC payloads. See [current limits](spec/responder.md).

[Draft contract](spec/i3c_vip_spec.md) · [Interface and transfer task](hdl/i3c_if.sv) · [Active example](examples/quickstart/i3c_quickstart.sv) · [Passive example](examples/passive/i3c_passive.sv)

Compile UVM first and expose its macro headers. From this root use sim/quickstart.f or sim/passive.f. From an external directory use `python /path/to/sim/run.py quickstart vlog -sv +incdir+/path/to/uvm/src` with UVM mapped. Instantiate i3c_if(clk,rst_n) in your top, connect the peer pins, create the example environment in your test and set its virtual interface using the vif key. The active example issues one default request. The passive environment relies on the enclosing test for phase duration.

The sample stream is agent.monitor.samples. The item test checks constructor defaults only. No simulation, interoperability, coverage closure or release claim.

[Checker](hdl/i3c_checker.sv) · [Preview configuration](spec/vip_config.json) · [Parent catalog](https://github.com/nguyenquanicd/VLSIT_OPEN_VIP_CORE)

The preview configuration documents the source interface. It has not been approved as a flow input. The self-test covers item construction only. The shared base snapshot comes from VLSIT_ASIC_VIP_DESIGN_AI_FLOW d27f1da35e6d.

## Extended transfers

[Block API, protocol options and limitations](spec/block_api.md) · Development source, verification deferred.


## Responder extension

Dynamic address assignment participant, SDR private access, broadcast and direct CCC selection and IBI request. [Integration and limitations](spec/responder.md). Verification deferred.


Call assign_addresses with available addresses and inspect returned identities. ccc_write takes a command, destination and byte queue. hdr_ddr_edges expects already framed bits and returns raw samples.

**Current limits** — Use settings and write ACK flags supported by the target. Broadcast affects all participating targets. The addressed target provides readback.


## Extended profile

[HDR-DDR framing, CRC5, multi-lane transport, hot join and IBI payloads](spec/extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## Capability discovery, fixed-length HDR-DDR and lane mapping

See the [profile API and configuration](spec/profiles.md). Runtime qualification is deferred.


## HDR-DDR preamble ownership and early termination

See the [advanced mode API and configuration](spec/modes.md). Runtime qualification is deferred.


## ENDXFER configuration with bounded HDR-DDR flow control

See the [combined mode API](spec/combinations.md). Runtime qualification is deferred.


## I3C target capability, ENDXFER and HDR-DDR responses

See the [peer and monitor API](spec/peer_modes.md). Runtime qualification is deferred.


## SDR segments and HDR-DDR symbols

See the [decoded transfer API](spec/monitor.md). Clone any published transaction before retaining or modifying it. Runtime qualification is deferred.


## Constrained stimulus and functional coverage

See [sequence classes and monitor coverage](spec/stimulus.md). Runtime qualification remains deferred.


## Sequenced operations

See [multi-step UVM operations](spec/services.md) for command fields and an example.


## Device discovery

[Handle multiple ENTDAA targets, directed address changes and identity reads](spec/discovery.md).

## Target events

See [queued IBI, Hot-Join and early read termination](spec/events.md).

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](spec/arbitration.md).

## Incremental discovery

See [Hot-Join and discovery](spec/join_discovery.md) for event arbitration, bounded assignment and partial reservations.

## Dynamic address changes

See [address remapping](spec/remap.md) for SETNEWDA permutations, temporary slots and identity confirmation after each move.

## Base pin checks

See the [property inventory](spec/pin_checks.md) for strict_pins configuration, signal assumptions and runtime status.

## Shared register target

See [private SDR and mapped HDR-DDR registers](spec/shared_registers.md) for cross-mode transfers, byte order and write protection.

## Controller pointer transfers

See [controller API and sequence](spec/pointer_controller.md) for pointer byte order, write handling and repeated START reads.

## Passive inventory

See [Track dynamic addresses and identity confirmation from passive I3C traffic](spec/passive_inventory.md). Runtime qualification remains NOT_RUN.

## Grouped identity reads

See [Collect I3C identities through multi-target directed CCC reads](spec/identity_group.md). Runtime qualification remains NOT_RUN.

## Mixed SDR message lists

See [Schedule pointer and direct I3C SDR messages with one deadline](spec/sdr_train.md). Runtime qualification remains NOT_RUN.

## Target event control

See [Control queued I3C interrupt and Hot Join events with ENEC and DISEC](spec/event_control.md). Runtime qualification remains NOT_RUN.

## SDR target NACK continuation

See [Continue I3C SDR lists after a private address NACK](spec/sdr_nack.md). Runtime qualification remains NOT_RUN.

## GETSTATUS Format 1

See [Implement direct I3C GETSTATUS Format 1 on controller and target](spec/get_status.md). Runtime qualification remains NOT_RUN.

## I3C transfer length CCCs

See [Implement I3C read write and IBI length controls](spec/length_cccs.md). Runtime qualification remains NOT_RUN.

## RSTACT and Target Reset Pattern

See [Implement I3C RSTACT and Target Reset Pattern](spec/target_reset.md). Runtime qualification remains NOT_RUN.

## Group addresses and multicast writes

See [Implement I3C group addressing and multicast writes](spec/group_addressing.md). Runtime qualification remains NOT_RUN.

## Passive group and reset inventory

See [Track I3C group addressing and target reset on the passive bus](spec/passive_group_reset.md). Runtime qualification remains NOT_RUN.

## Secondary controller topology

See [Exchange I3C target and group topology with secondary controllers](spec/secondary_topology.md). Runtime qualification remains NOT_RUN.

## Controller role negotiation

See [Model I3C controller role requests and GETACCCR offers](spec/controller_role.md). Runtime qualification remains NOT_RUN.

## Shared controller handoff

See [Hand off resolved I3C controller pins and recover through CE3](spec/shared_handoff.md). Runtime qualification remains NOT_RUN.

## Prepared controller handoff

See [Negotiate I3C secondary readiness and controller handoff delay](spec/handoff_preparation.md). Runtime qualification remains NOT_RUN.

## Automatic controller pass-back

See [Return borrowed I3C controller role to the prior owner](spec/controller_pass_back.md). Runtime qualification remains NOT_RUN.

## HDR-DDR Common Command Codes

See [Send broadcast and direct CCC chains in HDR-DDR](spec/hdr_ddr_ccc.md) for the controller interface against an external HDR-DDR CCC target.

## HDR-BT group lane configuration

See [Configure and read back I3C HDR-BT group formats through MLANE](spec/group_mlane.md). Runtime qualification remains NOT_RUN.

## HDR-BT block codec

See [Encode and decode I3C HDR-BT blocks across negotiated lanes](spec/hdr_bt_blocks.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT writes

See [Drive I3C HDR-BT writes from mode entry through target CRC acknowledgement](spec/hdr_bt_write.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT reads

See [Read I3C HDR-BT payloads with controller clocks and CRC verification](spec/hdr_bt_read.md). Runtime qualification remains NOT_RUN.

## HDR-BT restart chains

See [Chain I3C HDR-BT reads and writes through HDR Restart](spec/hdr_bt_chain.md). Runtime qualification remains NOT_RUN.

## HDR-BT target-driven SCL

See [HDR-BT reads with target-driven SCL](spec/hdr_bt_target_clock.md). Runtime qualification remains NOT_RUN.

## HDR-BT Common Command Codes

See [HDR-BT Common Command Codes](spec/hdr_bt_ccc.md). Runtime qualification remains NOT_RUN.

## HDR-BT event and read-limit commands

See [HDR-BT event and read-limit commands](spec/hdr_bt_event_limits.md). Runtime qualification remains NOT_RUN.

## Group membership in HDR-BT

See [Group membership in HDR-BT](spec/hdr_bt_groups.md). Runtime qualification remains NOT_RUN.

## Passive HDR-BT and group inventory

See [Passive HDR-BT monitoring and group inventory](spec/hdr_bt_monitor.md). Runtime qualification remains NOT_RUN.

## HDR-BT target information queries

See [HDR-BT target information queries](spec/hdr_bt_queries.md). Runtime qualification remains NOT_RUN.

## SDR bus context announcements

See [SDR bus context announcements](spec/bus_context.md). Runtime qualification remains NOT_RUN.

## HDR-BT MLANE queries

See [HDR-BT MLANE queries](spec/hdr_bt_mlane_get.md). Runtime qualification remains NOT_RUN.

## HDR-BT topology announcements

See [HDR-BT topology announcements](spec/hdr_bt_topology.md). Runtime qualification remains NOT_RUN.

## HDR-BT reset action reads

See [Read I3C reset action and recovery timing in HDR-BT](spec/hdr_bt_reset_reads.md). Runtime qualification remains NOT_RUN.

## SDR and HDR-BT exchange timing commands

See [I3C exchange timing commands in SDR and HDR-BT](spec/exchange_timing_cccs.md). Runtime qualification remains NOT_RUN.
