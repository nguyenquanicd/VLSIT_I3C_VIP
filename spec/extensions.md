# I3C · HDR-DDR framing, CRC5, multi-lane transport, hot join and IBI payloads

## API

Use hdr_encode and hdr_decode with command, address, data words and context-specific preambles. The encoder includes the command parity adjustment, odd/even position parities and CRC token. Send single-lane symbols with hdr_ddr_edges. Use i3c_lanes_if.exchange for prearranged lane groups and ownership masks. Use accept_event opposite hot_join or send_ibi. Invoke arbitrate_sdr on a resolved SDA bus to detect arbitration loss. Run these standalone tasks outside serve.

## Integration limits

Use settings and write ACK flags supported by the target. Broadcast affects all participating targets. The addressed target provides readback.

Use the updated sim/i3c_vip.f from the repository root with UVM compiled first. Additional standalone interfaces and modules require explicit instantiation. The default UVM agent does not automatically enable them. Run standalone tasks only while their pins have no other active driver. Provide external reset and timeout handling.

## Source map

- [hdl/i3c_advanced.sv](../hdl/i3c_advanced.sv)
- [hdl/i3c_responder_if.sv](../hdl/i3c_responder_if.sv)
- [hdl/i3c_if.sv](../hdl/i3c_if.sv)
- [hdl/i3c_block.svh](../hdl/i3c_block.svh)

## Reference and evidence

Design reference — MIPI I3C Basic 1.2, HDR-DDR, Hot-Join and IBI. Development source only. Simulation, conformance, coverage, mutation and independent RTL qualification are NOT_RUN. Never substitute these stimulus utilities for a separately sourced RTL DUT.


## Capability discovery, fixed-length HDR-DDR and lane mapping

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## HDR-DDR preamble ownership and early termination

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## ENDXFER configuration with bounded HDR-DDR flow control

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## I3C target capability, ENDXFER and HDR-DDR responses

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

## HDR-BT group lane configuration

See [Configure and read back I3C HDR-BT group formats through MLANE](group_mlane.md). Runtime qualification remains NOT_RUN.

## HDR-BT block codec

See [Encode and decode I3C HDR-BT blocks across negotiated lanes](hdr_bt_blocks.md). Runtime qualification remains NOT_RUN.
