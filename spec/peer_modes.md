# I3C · I3C target capability, ENDXFER and HDR-DDR responses

## Usage

Set enable_hdr, assigned and dynamic_addr or complete DAA. The target answers GETCAPS and stages, applies and reads back ENDXFER. Match write_ack to the controller. reject_next requests a NACK. write_limit can stop a write early when the controller releases the preamble. For unmapped commands queue read words in replies before entry. Captured packets expose command in meta, dynamic address, direction, count and received or transmitted words. Code 2 denotes parity, 3 CRC, 6 NACK and 7 early termination.

## Integration

Use pull-ups and matching flow-control capabilities. Mapped reads use the shared byte store.

Use sim/i3c_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/i3c_responder_if.sv](../hdl/i3c_responder_if.sv)

See [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — MIPI I3C Basic 1.2, HDR-DDR, Hot-Join and IBI. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.

## Target events

See [queued IBI, Hot-Join and early read termination](events.md).

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](arbitration.md).

## Incremental discovery

See [Hot-Join and discovery](join_discovery.md) for event arbitration, bounded assignment and partial reservations.

## Shared register target

See [private SDR and mapped HDR-DDR registers](shared_registers.md) for cross-mode transfers, byte order and write protection.

## Target event control

See [Control queued I3C interrupt and Hot Join events with ENEC and DISEC](event_control.md). Runtime qualification remains NOT_RUN.
