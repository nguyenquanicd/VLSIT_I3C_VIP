# I3C Basic bus test services

## Fixed test pattern

Enable `test_pattern_enable` on the responder to support the GETCAPS Format 2 selector TESTPAT (`5Ah`). In SDR, call `i3c_if.read_test_pattern` or `i3c_read_test_pattern_seq` with the target's dynamic address and a requested prefix length of one to four bytes. The returned word holds the received bytes most significant byte first. A four-byte read returns `32'ha55aa55a`. The controller terminates the transaction at the requested byte boundary and reports status 6 when a received byte differs from the specified pattern. A target without TESTPAT support NACKs the directed address.

In HDR-BT, enable the existing HDR-BT CCC support on the responder and send directed GETCAPS with defining byte TESTPAT through `hdr_bt_ccc`. Use the addressed target's active common or Multi-Lane format. The normal CRC-16 or negotiated CRC-32 protects the four-byte reply. The controller result returns the four data bytes when the message completes.

The passive accessor `get_test_pattern` returns the received word and byte count for a completed SDR or HDR-BT response. Enable `track_addresses` for SDR so the monitor associates the read with the TESTPAT selector.

## Vendor Test Mode

Enable `vendor_test_enable` on targets that participate in the optional SDR ENTTM broadcast. Call `set_vendor_test_mode` or start `i3c_vendor_test_mode_seq` with `p_enable=1` before Dynamic Address Assignment. Targets that already have a dynamic address can be returned to the unassigned state with RSTDAA before issuing ENTDAA.

Each participating target generates one simulator-seeded pseudo-random value per transition into Vendor Test Mode. It uses that value in PID bits 31:0 for ENTDAA and sets the random-PID selector in bit 32. The manufacturer ID is preserved. The value stays stable when a target retries arbitration in the same test-mode interval. GETPID returns the PID used to assign the current dynamic address. The passive monitor exposes the ENTTM selector through `get_vendor_test_mode` and the wire PID in its existing ENTDAA inventory.

Broadcast ENTTM with `p_enable=0` to return future DAA rounds to the configured PID. Pin reset and a nonzero Target Reset action exit test mode. An existing dynamic-address binding retains its assigned PID until that address is cleared. The broadcast ACK confirms bus delivery. Check captured DAA identities to observe which targets acted on ENTTM.

Runtime qualification remains NOT_RUN.

[MIPI I3C Basic v1.2, ENTTM](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=120) · [Provisioned ID](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=77) · [TESTPAT](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=222)
