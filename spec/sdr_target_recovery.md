# SDR Target recovery for TE0 and TE1

The I3C responder implements the recovery procedures in [I3C Basic v1.2 sections 4.3.8.1.1, 4.3.8.1.2 and 4.3.8.1.9](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=165).

- TE0 occurs when an assigned Target sees a reserved broadcast-alias write header or 7Eh with the read bit set. The detector is bypassed during ENTDAA.
- TE1 occurs when a Target sees invalid parity on the CCC code immediately after the broadcast write header. A failed CCC does not update the command state or enter HDR.

During recovery, the Target releases SDA and stops interpreting START, STOP, addresses and payload. It also defers queued IBI and CRR requests. The Target resumes SDR after the four-fall HDR Exit pattern and its following STOP. Call the controller interface's `hdr_exit` task to issue that recovery sequence. The optional `sdr_idle_recovery_enable` setting also allows return to SDR when both lines stay high for more than 60 µs. Use `sdr_hdr_exit_min_hold` to set the minimum duration between pattern edges for the simulated bus.

The controller issues the same pattern automatically on a broadcast address NACK through [CE2 recovery](sdr_controller_recovery.md).

The target request mailbox publishes a completed recovery with `sdr_error` and `sdr_recovery`. The `id` field contains the header and a TE1 packet retains the observed CCC code in `data[0]`. The target keeps its Dynamic Address and application configuration.

Enable `observe_sdr_target_errors` in the UVM monitor to report the same patterns from bus samples. Use it after address assignment, when TE0 rules apply. Match the monitor's `sdr_idle_recovery_enable` and `sdr_hdr_exit_min_hold` to the target profile. A recovery observation retains the original failing segment, sets `malformed`, and identifies how the decoder returned to SDR. The monitor clock must resolve the bus transitions.

Runtime qualification is deferred.
