# I3C · HDR-DDR preamble ownership and early termination

## Usage

flow_ddr handles optional write ACK, target termination on writes, bounded variable-length reads and optional CRC on early termination. Match write_ack, early and crc_after_stop to the target configuration. Set ddr_setup_ticks and ddr_hold_ticks before calling. transferred counts complete words. Status 6 indicates NACK, 7 controlled early completion and 3 CRC failure.

## Integration

Configure ENDXFER and bus pull-ups for the target before requesting flow control. max_read bounds the receive buffer. See the [MIPI flow control FAQ](https://www.mipi.org/resources/I3C-frequently-asked-questions).

Use sim/i3c_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/i3c_block.svh](../hdl/i3c_block.svh)

See [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — MIPI I3C Basic 1.2, HDR-DDR, Hot-Join and IBI. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.
