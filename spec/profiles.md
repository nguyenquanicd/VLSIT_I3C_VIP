# I3C · Capability discovery, fixed-length HDR-DDR and lane mapping

## Usage

managed_ddr queries GETCAPS on first use, retries the broadcast header, enters HDR0 and exits after the fixed-length payload. Pre-size data for reads. Status 4 means unsupported or unavailable, 5 means unknown bus data. Delete cached capabilities after address changes. mapped_exchange accepts a permutation and the number of driven bits before release.

## Integration

Use settings and write ACK flags supported by the target. Broadcast affects all participating targets. The addressed target provides readback.

Use sim/i3c_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/i3c_advanced.sv](../hdl/i3c_advanced.sv)
- [hdl/i3c_block.svh](../hdl/i3c_block.svh)

See [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — MIPI I3C Basic 1.2, HDR-DDR, Hot-Join and IBI. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## HDR-DDR preamble ownership and early termination

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## ENDXFER configuration with bounded HDR-DDR flow control

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## I3C target capability, ENDXFER and HDR-DDR responses

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
