# Unreleased

Initial unverified initiator and pin monitor preview.

## Unreleased block API

SDR private multi-byte writes, assigned-address reads with T-bit termination, broadcast write CCC payloads. Verification deferred.


## Responder extension

Dynamic address assignment participant, SDR private access, broadcast and direct CCC selection and IBI request. [Integration and limitations](spec/responder.md). Verification deferred.


## Unreleased extended profile

HDR-DDR framing, CRC5, multi-lane transport, hot join and IBI payloads. See [integration notes](spec/extensions.md).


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


## HDR-DDR integrity and SDR parity

The HDR-DDR monitor accumulates CRC5 over the command and payload, checks word parity, and validates the received trailer when present. Enable check_sdr_parity only for SDR writes using parity in the ninth slot. Leave it off when ACK-based legacy traffic shares the segment.

Runtime qualification remains deferred.
