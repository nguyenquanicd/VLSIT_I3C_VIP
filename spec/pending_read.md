# I3C Pending Read Notification

Configure an assigned Target with `pending_read_support=1` and BCR bit 2 set. GETCAPS advertises the contract in GETCAP3 bit 6. After the bench has negotiated the vendor-specific enable policy, set `pending_read_notifications_enabled=1`. Ordinary IBI admission still follows ENEC and DISEC.

Call `queue_pending_read(mdb,context_bytes,data,retries)` to submit an IBI with a Pending Read Notification MDB and stage the data for the subsequent Private Read. The MDB must have interrupt group `3'b101`. Select the lower five bits according to the application contract. The Target arms the data only after the Controller accepts the IBI and clocks the MDB. An IBI NACK leaves the data unavailable and can trigger a retry within the configured limit. The Target accepts one queued or active notification at a time.

The next SDR Private Read to that Target consumes the armed data before any regular read policy or register data. Select a read bound large enough for the entire payload. A short read can discard bytes after the Controller terminates it. Reset and address loss discard the pending data. Pin reset and a nonzero Target Reset action also clear notification enablement.

On the Controller, call `receive_pending_read` with a mask of negotiated Targets to obtain the source address, MDB and optional context bytes. Then call `fetch_pending_read_sdr` with the notice before unrelated reads to that address. The UVM sequence `i3c_pending_read_seq` performs both calls and returns the notice and payload on the same command. Use `p_ibi_status` for separate IBI diagnostics and the inherited status for the fetched result. The split calls let a bench collect notices from several Targets and fetch their data in a different order.

Controller status 8 means an accepted IBI carried a different MDB group. An IBI context truncated by the capture limit still arms the read obligation and sets `context_truncated`. If the MDB is valid and a later IBI sample is corrupt, the Controller keeps the notice and reports IBI status 5. The fetch reports status 4 if its read limit cuts off a payload with more data. The passive `get_pending_read_notice` accessor decodes a transaction already identified as a target-initiated IBI.

## Reminder IBIs

After the first IBI has been accepted and before its data has been fetched, call `queue_pending_read_reminder(retries)` to resend the same MDB and context bytes. The bench decides when to request the reminder. Only one reminder can be queued at a time. Ordinary IBI enable and retry rules still apply. An accepted or rejected reminder leaves the original data and selected read mode in place. Fetching the data cancels any queued reminder.

For a Controller that collects IBIs before fetching, create a `pending_read_tracker` and pass it as the optional last argument of `receive_pending_read`. The tracker keeps one notice per Target address. Repeated notices with the same MDB refresh the context and produce one fetch obligation. A different MDB from that address before the previous notice is taken reports status 9 and preserves the existing notice. Call `take_notice(address,notice)` immediately before the selected fetch. If the fetch never reaches the Target, the bench may put the notice back with `record_notice`. Clear the tracker on bus reset or clear an individual entry on address loss. Immediate UVM service continues to fetch within the same command.

## HDR-BT follow-up

Select the HDR-BT contract by passing `use_hdr_bt=1` and the negotiated 32-bit read command to `queue_pending_read`. The notification still travels as an SDR IBI. The Target reserves its staged data for the private HDR-BT read at its dynamic address with that command. SDR reads and unrelated HDR-BT commands use their ordinary response policies. The matching read consumes the staged data after the header is accepted, so a read that fails later can require a new notification.

After `receive_pending_read`, call `fetch_pending_read_hdr_bt` with the notice, active format, negotiated command, CRC choice and exact logical byte count. Obtain the count from the private contract, such as from the IBI context. The controller sets an even wire read bound and strips a required zero pad from a CRC-verified odd-length response. A wire-length or pad mismatch returns `BT_FRAMING`. The passive `get_pending_read_hdr_bt` accessor can correlate a captured generic read against the same notice, command and length.

For immediate fetch in UVM, set `p_use_hdr_bt=1` on `i3c_pending_read_seq` and supply `p_hdr_format`, `p_hdr_command` and `p_crc32` as negotiated. In this mode `p_max_read_bytes` carries the exact logical byte count. `p_hdr_status` returns the HDR-BT result alongside the SDR `p_ibi_status`.

## HDR-DDR follow-up

On a Target with `enable_hdr=1`, pass `use_hdr_bt=0`, the negotiated eight-bit read opcode as `hdr_command`, and `use_hdr_ddr=1` to `queue_pending_read`. The read opcode has bit 7 set. The Target reserves the payload for that address and command, and the notification itself still travels as an SDR IBI. An HDR-DDR command rejected before data leaves the pending payload available. Once the matching read is accepted, the payload is consumed.

Call `fetch_pending_read_hdr_ddr` with the notice, opcode and exact logical byte count. It uses normal HDR-DDR entry, word parity and CRC. Bytes are packed high byte first in each data word, with a zero low byte in the last word for an odd-length payload. The controller checks the read length and pad, and returns only logical bytes. The passive accessor `get_pending_read_hdr_ddr` applies the same address, opcode and length checks to a complete HDR-DDR observation with a valid CRC.

For immediate UVM service, set `p_use_hdr_ddr=1`, pass the opcode in `p_hdr_command` and provide the exact byte count in `p_max_read_bytes`. The inherited status reports the HDR-DDR result. `p_ibi_status` preserves the original SDR IBI result.

Runtime qualification remains NOT_RUN.

[MIPI I3C Basic v1.2, Pending Read Notification](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=93) · [Reminder behavior](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=94)
