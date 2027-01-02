# SDR Target error recovery

## TE0 and TE1

The I3C responder implements the recovery procedures in [I3C Basic v1.2 sections 4.3.8.1.1, 4.3.8.1.2 and 4.3.8.1.9](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=165).

- TE0 occurs when an assigned Target sees a reserved broadcast-alias write header or 7Eh with the read bit set. The detector is bypassed during ENTDAA.
- TE1 occurs when a Target sees invalid parity on the CCC code immediately after the broadcast write header. A failed CCC does not update the command state or enter HDR.

During recovery, the Target releases SDA and stops interpreting START, STOP, addresses and payload. It also defers queued IBI and CRR requests. The Target resumes SDR after the four-fall HDR Exit pattern and its following STOP. Call the controller interface's `hdr_exit` task to issue that recovery sequence. The optional `sdr_idle_recovery_enable` setting also allows return to SDR when both lines stay high for more than 60 µs. Use `sdr_hdr_exit_min_hold` to set the minimum duration between pattern edges for the simulated bus.

The controller issues the same pattern automatically on a broadcast address NACK through [CE2 recovery](sdr_controller_recovery.md).

The target request mailbox publishes a completed recovery with `sdr_error` and `sdr_recovery`. The `id` field contains the header and a TE1 packet retains the observed CCC code in `data[0]`. The target keeps its Dynamic Address and application configuration.

Enable `observe_sdr_target_errors` in the UVM monitor to report the same patterns from bus samples. Use it after address assignment, when TE0 rules apply. Match the monitor's `sdr_idle_recovery_enable` and `sdr_hdr_exit_min_hold` to the target profile. A recovery observation retains the original failing segment, sets `malformed`, and identifies how the decoder returned to SDR. The monitor clock must resolve the bus transitions.

## TE2 write-data parity

For a private write, an invalid data T-bit or an unknown data byte aborts the segment. The responder ignores the remaining data and resumes at STOP or Repeated START. The failed segment does not commit its queued register or routed writes. A parity error on the first CCC code after 7Eh/W still uses TE1.

For CCC write data, the responder defaults to discarding the remainder until STOP. Set `te2_preserve_direct_ccc` to retain a valid Direct CCC context and accept a following Repeated START. A failed broadcast-address payload, including a damaged Defining Byte before a selector, always waits for STOP. These recovery choices follow [I3C Basic v1.2 section 4.3.8.1.3](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=166).

The request mailbox reports `SDR_ERROR_TE2` and the boundary that ended recovery. Its data queue contains the prefix received before the corrupt byte. The final sideband entry holds the failing byte in bits 8:1 and the observed T-bit in bit 0. The passive monitor preserves the failing byte and T-bit in its normal capture and reports the recovery boundary. Enable `observe_sdr_target_errors` and match `te2_preserve_direct_ccc` between the responder and monitor.

## TE6 read-data contention

Set `te6_monitor_enable` on the responder to detect [TE6 in I3C Basic v1.2 section 4.3.8.1.7](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=167). During a private or Direct CCC read, the responder compares each driven data bit against resolved SDA at the rising edge of SCL. On a mismatch, it releases SDA and any active MLANE probe lanes at the following falling edge, then waits for STOP or Repeated START. A Repeated START can continue a Direct CCC with its cached command. A STOP closes that context.

The request mailbox reports `SDR_ERROR_TE6` and `SDR_RECOVERY_STOP` or `SDR_RECOVERY_RESTART`. Its data contains only complete bytes sent before the mismatch. A failed private read does not advance its register pointer. A pending read notification remains available after a TE6 failure. Scripted mailbox replies still represent individual response attempts. ENTDAA arbitration and the controller's normal read termination remain outside the TE6 data comparison.

For passive monitoring, enable `observe_sdr_target_contention` and connect the target driver indications to the monitor interface. Connect `target_sda_observe_out` to the responder's `sda_out` and `target_sda_observe_oe` to `sda_oe && sdr_read_data_driving`. The monitor uses these signals and resolved SDA to report the mismatch and the following STOP or Repeated START.

## TE4 unexpected ENTDAA header

After a valid ENTDAA CCC, the Target expects 7Eh/R after each Repeated START. Any other header causes [TE4](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=166). The Target releases SDA through the NACK slot and ignores subsequent traffic until STOP, even if a later Repeated START carries the correct header. It defers IBI and CRR while ENTDAA is in progress.

STOP clears the ENTDAA context and releases the hold. Addresses assigned in earlier rounds remain valid. A Target without a Dynamic Address waits for another ENTDAA command to take part in arbitration. The request mailbox records the unexpected header in `id` and reports `SDR_ERROR_TE4` with `SDR_RECOVERY_STOP`.

Enable `observe_sdr_target_errors` for passive TE4 reporting. The monitor records the failing header and its resolved ACK slot and closes the observation at STOP.

Runtime qualification is deferred.
