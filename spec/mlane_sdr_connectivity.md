# Probe HDR-BT extra lanes with SDR MLANE GET

With HDR-BT Multi-Lane enabled on the target, the SDR MLANE Direct GET for defining byte 23h returns the current dynamic-address format on SDA0. The target concurrently drives the same byte and final T-bit on the available additional lanes. A dual-lane target drives SDA1. A quad-capable target drives SDA1 through SDA3. A single-lane target leaves the extra lines released. The target derives this response width from its supported formats, so connectivity can be probed when its active format is still one lane.

Connect the existing resolved HDR-BT SDA signals between controller and targets. Use `probe_hdr_bt_lanes(address, requested_format, observed_format, matched_lanes, status)` to read the active format and compare the copied byte and T-bit on each lane. Status 17 reports a missing or mismatched copy on a lane required by the proposed format. Use `read_hdr_bt_format` with the optional `mlane_sdr_capture` for raw pin samples. This digital comparison detects unresolved and unequal samples. A default all-zero byte cannot distinguish a valid copy from a line stuck at zero.

Set the final `check_connectivity` argument on `configure_hdr_bt_lanes` or `configure_group_hdr_bt_lanes` to require this check before the SET operation. Group configuration probes each member individually by dynamic address. Readback after the SET still confirms the configured format.

See [MIPI I3C Basic §6.7.3.6 and Figure 161](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=418).

Runtime qualification remains NOT_RUN.
