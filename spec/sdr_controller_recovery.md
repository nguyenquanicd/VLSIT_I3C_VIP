# SDR Controller error recovery

## CE0 malformed Direct CCC response

The controller terminates a malformed Direct CCC response, sends STOP, and retries the complete CCC once. The retry sends the broadcast header, opcode, optional Defining Byte, and target selector again, as described in [I3C Basic v1.2 section 4.3.8.2.1](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=169).

The response reader applies the command's minimum and maximum byte counts and any explicit allowed lengths. Unknown data or termination samples, early termination below the minimum, and extra continuation beyond the maximum count as malformed responses. Explicit controller termination remains available for commands such as GETCAPS TESTPAT. Only a successful response supplies payload bytes.

The single-target and grouped identity services use the same response reader. In a grouped read, the controller retries the failing target and issues a new CCC prefix before continuing with the remaining targets. GETACCCR cancels a malformed response before STOP and retries within the original service timeout. Broadcast and target address NACKs retain their existing service-specific recovery.

## CE2 broadcast address NACK

The controller emits HDR Exit followed by STOP when an SDR broadcast write header (7Eh/W) receives a resolved NACK. This follows [I3C Basic v1.2 section 4.3.8.2.3](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=170).

The recovery applies to CCC access, Dynamic Address Assignment and Hot-Join follow-up, broadcast arbitration before private access, event configuration, target reset selection, controller handoff, and attempts to enter HDR. Existing service status and retry budgets still apply. After a broadcast NACK, the controller completes the recovery before retrying. A NACK on an addressed Target header uses that service's normal STOP or retry path. An unresolved ACK sample retains the service's existing error status and ordinary STOP.

The recovery holds SCL low during four falling edges on SDA, then generates STOP. The controller interface's `ce2_exit_hold` sets the minimum spacing for recovery edges and defaults to 40 ns. Choose a value that meets the bus timing constraints.

Set `observe_sdr_controller_errors` on the passive monitor configuration to report CE2 recovery. The observation retains the failed broadcast header and reports `SDR_ERROR_CE2` with `SDR_RECOVERY_HDR_EXIT` after the recovery completes. The monitor clock must resolve the edge spacing.

## CE1 transmit monitoring

Set `ce1_monitor_enable` on the controller interface to compare intended SDR bits against resolved SDA while SCL is high. Checked paths include private and register transfers, the block interface, common CCC access, and ACK/NACK and termination during IBI reception. Arbitration and ENTDAA identity traffic use their normal resolution rules.

The controller ends the attempt with STOP on the first mismatch. The block interface and common CCC services can retry once. Arbitrated private and register services retry within their existing attempt and cycle budgets. The IBI receive service can wait for one subsequent event within its original budget. A retry reissues the transaction from its address phase; writes the Target accepted before the mismatch may already have taken effect.

`ce1_errors` counts detected mismatches. The status-bearing services return `SDR_CE1_STATUS` (12) when a mismatch remains their final error. The common CCC write interface returns an unsuccessful ACK result when it exhausts recovery. Checked transfers require `sda_in` to reflect the resolved bus.

Specialized services use the same SDA comparison for Target Reset selection, GETACCCR, group assignment, topology announcements, directed identity reads, event masks, MLANE, ENDXFER, HDR capability discovery and mode entry. Target Reset sends the reset pattern only after all selections succeed. A failed handoff cancellation ends the attempt without issuing another offer. Group and event writes retain progress for recipients completed before a mismatch; topology retries are local to the affected broadcast frame.

Runtime qualification is deferred.
