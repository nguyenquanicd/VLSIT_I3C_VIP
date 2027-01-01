# I3C Basic Async Mode 0 IBI timestamps

Enable the Timing Control profile, set BCR bit 2 on the target, and select Mode 0 through SETXTIME. The CCC can be delivered through SDR or HDR-BT. The timestamp-bearing IBI itself runs in SDR.

Call target `queue_mode0_ibi(event_code, application_data, retries)` when the event occurs. It returns whether the request was queued. The target preserves the event time across arbitration losses and NACK retries. At the ACK and MDB T-bit edges it samples its modeled oscillator and produces an MDB with group 4, followed by the low and high T_C1 bytes and the T_C2 byte. Application data follows the timestamp. Configure the nominal oscillator with `timing_frequency`. Set `timing_actual_hz` to model a different oscillator rate, or clear `timing_count_calibration` to emit zero for T_C2. A count overflow sends the all-ones sentinel and sets the sticky GETXTIME flag. A completed GETXTIME or a target reset clears the flag. A configured IBI size limit below four bytes prevents the timed request from being sent.

For pin-level reception, supply a new `mode0_ibi_capture` as the final argument of `receive_event`, enable payload reception for the source address, and budget at least four bytes. Use `decode_mode0_timestamp(payload, capture.ack_ns, capture.mdb_t_ns, nominal_frequency)` after reception. The frequency argument is the byte obtained from GETXTIME. Use an unknown frequency to indicate that no GETXTIME data is available. For UVM, configure `p_mode0` and enter each participating source's GETXTIME frequency in `p_timing_frequency` on `i3c_receive_event_cmd`. Read the result from `p_timestamp`. To extend the measurement window, optionally set `mdb_stall` on the capture or `p_mdb_stall` in UVM.

The result reports the raw counters, overflow and timestamp validity. A nonzero T_C2 enables reconstruction from the measured calibration interval. A zero T_C2 uses the nominal frequency. A zero T_C1, an overflow, or missing fallback frequency leaves the timestamp invalid. The reconstructed event time uses the simulator's nanosecond time base. Applications that have identified a passive SDR observation as a Mode 0 IBI can call `get_mode0_ibi_timestamp` on that observation.

See [MIPI I3C Basic §6.6.3.2](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=379).

Runtime qualification remains NOT_RUN.
