# I3C · SDR segments and HDR-DDR symbols

## Usage

Capture SDR address and data through STOP or repeated START. ninth stores the raw ninth bit. ENTHDR0 switches to DDR capture on both clock edges. The separate HDR item exposes command, preambles, data words, parity, rejection, termination and optional CRC fields until the exit pattern.

Connect agent.monitor.transfers to a subscriber of i3c_transfer. The existing samples port continues to publish i3c_sample on the reference clock. Set cfg.en_monitor_ap to zero to suppress decoded publication. cfg.en_cov controls pin coverage construction and cfg.trace_en enables transaction logging.

The monitor holds an objection while a transfer is open. Its outstanding_ap publishes the current count, and in_reset records sampled reset state. cfg.drain_time_ns adds phase drain time. cfg.decode_limit defaults to 200000 sample clocks and zero disables expiration. Expiration flushes partial records with malformed set. Sampled reset publishes unfinished records with aborted_by_reset set before clearing the decoder.

For serial links choose a reference rate that resolves every protocol transition. Only the fields visible at sampled edges can be reconstructed.

The base driver calls item_done at completion, including cancellation. The completion enum distinguishes OK, ERROR, ABORTED_BY_RESET and TIMEOUT. The existing status is the BFM return code. Subclasses can override pre_drive, post_drive and post_observe. Payload comparison excludes timing, completion and diagnostic metadata. All scalar and queue payload fields retain physical positions. For a list of fields consult do_compare in the item and monitor sources.

Each published object is a new observation. Call clone() before retaining or modifying a received transaction.

## Integration

Sample resolved SDA often enough to see all DDR edges and exit transitions. CRC and parity fields contain observed bits.

Use sim/i3c_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [uvm/i3c_agent.svh](../uvm/i3c_agent.svh)
- [uvm/i3c_cfg.svh](../uvm/i3c_cfg.svh)
- [uvm/i3c_driver.svh](../uvm/i3c_driver.svh)
- [uvm/i3c_item.svh](../uvm/i3c_item.svh)
- [uvm/i3c_monitor.svh](../uvm/i3c_monitor.svh)

See [target behavior](peer_modes.md), [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — MIPI I3C Basic 1.2, HDR-DDR, Hot-Join and IBI. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## HDR-DDR integrity and SDR parity

The HDR-DDR monitor accumulates CRC5 over the command and payload, checks word parity, and validates the received trailer when present. Enable check_sdr_parity only for SDR writes using parity in the ninth slot. Leave it off when ACK-based legacy traffic shares the segment.


## Device discovery

[Handle multiple ENTDAA targets, directed address changes and identity reads](discovery.md).

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](arbitration.md).

## Passive inventory

See [Track dynamic addresses and identity confirmation from passive I3C traffic](passive_inventory.md). Runtime qualification remains NOT_RUN.

## GETSTATUS Format 1

See [Implement direct I3C GETSTATUS Format 1 on controller and target](get_status.md). Runtime qualification remains NOT_RUN.

## I3C transfer length CCCs

See [Implement I3C read write and IBI length controls](length_cccs.md). Runtime qualification remains NOT_RUN.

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

## Managed HDR-BT writes

See [Drive I3C HDR-BT writes from mode entry through target CRC acknowledgement](hdr_bt_write.md). Runtime qualification remains NOT_RUN.

## Passive HDR-BT and group inventory

See [Passive HDR-BT monitoring and group inventory](hdr_bt_monitor.md). Runtime qualification remains NOT_RUN.
