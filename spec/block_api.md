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

Deferred scope — No ENTDAA, HDR, in-band interrupt handling, direct CCC or legacy arbitration. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.
