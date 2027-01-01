# I3C SDR Pending Read Notification

Configure an assigned Target with `pending_read_support=1` and BCR bit 2 set. GETCAPS advertises the contract in GETCAP3 bit 6. After the bench has negotiated the vendor-specific enable policy, set `pending_read_notifications_enabled=1`. Ordinary IBI admission still follows ENEC and DISEC.

Call `queue_pending_read(mdb,context_bytes,data,retries)` to submit an IBI with a Pending Read Notification MDB and stage the data for the subsequent Private Read. The MDB must have interrupt group `3'b101`. Select the lower five bits according to the application contract. The Target arms the data only after the Controller accepts the IBI and clocks the MDB. An IBI NACK leaves the data unavailable and can trigger a retry within the configured limit. The Target accepts one queued or active notification at a time.

The next SDR Private Read to that Target consumes the armed data before any regular read policy or register data. Select a read bound large enough for the entire payload. A short read can discard bytes after the Controller terminates it. Reset and address loss discard the pending data. Pin reset and a nonzero Target Reset action also clear notification enablement.

On the Controller, call `receive_pending_read` with a mask of negotiated Targets to obtain the source address, MDB and optional context bytes. Then call `fetch_pending_read_sdr` with the notice before unrelated reads to that address. The UVM sequence `i3c_pending_read_seq` performs both calls and returns the notice and payload on the same command. Use `p_ibi_status` for separate IBI diagnostics and the inherited status for the fetched result. The split calls let a bench collect notices from several Targets and fetch their data in a different order.

Controller status 8 means an accepted IBI carried a different MDB group. An IBI context truncated by the capture limit still arms the read obligation and sets `context_truncated`. If the MDB is valid and a later IBI sample is corrupt, the Controller keeps the notice and reports IBI status 5. The fetch reports status 4 if its read limit cuts off a payload with more data. The passive `get_pending_read_notice` accessor decodes a transaction already identified as a target-initiated IBI.

This profile serves the follow-up read in SDR. Runtime qualification remains NOT_RUN.

[MIPI I3C Basic v1.2, Pending Read Notification](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=93)
