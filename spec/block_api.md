# I3C block API

SDR private multi-byte writes, assigned-address reads with T-bit termination, broadcast write CCC payloads. Reference profile — MIPI I3C Basic SDR profile.

Create a i3c_seq and assign transaction = i3c_item::type_id::create("request") on that sequence. Set transaction.extended_mode to 1. Fill transaction.words and optional masks using push_back before starting on the active sequencer. Each entry is a 32-bit four-state value. Set the scalar options explicitly as needed. These options are independent of the original single-request fields.

Use assigned target addresses for private transfers. For a broadcast write the first byte is the CCC. For reads allocate one word per requested byte and use responses.size() for the actual receive count. Use resolved SDA with an external pull-up.

| Transaction field | Initial value |
|---|---|
| opt_addr | 32 |
| opt_read_en | 0 |
| opt_broadcast | 0 |

Status 0 indicates task completion, 1 rejects an invalid option or length, 2 reports a bus or frame error, 3 reports busy or arbitration loss, and 4 reports reset or watchdog expiry. Inspect responses and words after the sequence finishes. A partial result following reset is invalid. Increase cfg.max_cycles for long transfers.

The initial single-role scope is extended below. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.


## Updated scope

SDR target, dynamic addressing, direct write CCC, IBI arbitration and raw HDR-DDR edges. Call assign_addresses with available addresses and inspect returned identities. ccc_write takes a command, destination and byte queue. hdr_ddr_edges expects already framed bits and returns raw samples.

Use settings and write ACK flags supported by the target. Broadcast affects all participating targets. The addressed target provides readback. See [responder usage](responder.md).


## Extended profile

[HDR-DDR framing, CRC5, multi-lane transport, hot join and IBI payloads](extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## Capability discovery, fixed-length HDR-DDR and lane mapping

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## HDR-DDR preamble ownership and early termination

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## ENDXFER configuration with bounded HDR-DDR flow control

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## I3C target capability, ENDXFER and HDR-DDR responses

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

## Target events

See [queued IBI, Hot-Join and early read termination](events.md).

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](arbitration.md).

## RSTACT and Target Reset Pattern

See [Implement I3C RSTACT and Target Reset Pattern](target_reset.md). Runtime qualification remains NOT_RUN.

## Group addresses and multicast writes

See [Implement I3C group addressing and multicast writes](group_addressing.md). Runtime qualification remains NOT_RUN.
