# SDR Controller recovery for CE2

The controller emits HDR Exit followed by STOP when an SDR broadcast write header (7Eh/W) receives a resolved NACK. This follows [I3C Basic v1.2 section 4.3.8.2.3](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=170).

The recovery applies to CCC access, Dynamic Address Assignment and Hot-Join follow-up, broadcast arbitration before private access, event configuration, target reset selection, controller handoff, and attempts to enter HDR. Existing service status and retry budgets still apply. After a broadcast NACK, the controller completes the recovery before retrying. A NACK on an addressed Target header uses that service's normal STOP or retry path. An unresolved ACK sample retains the service's existing error status and ordinary STOP.

The recovery holds SCL low during four falling edges on SDA, then generates STOP. The controller interface's `ce2_exit_hold` sets the minimum spacing for recovery edges and defaults to 40 ns. Choose a value that meets the bus timing constraints.

Set `observe_sdr_controller_errors` on the passive monitor configuration to report CE2 recovery. The observation retains the failed broadcast header and reports `SDR_ERROR_CE2` with `SDR_RECOVERY_HDR_EXIT` after the recovery completes. The monitor clock must resolve the edge spacing.

Runtime qualification is deferred.
