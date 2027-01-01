# I3C SDR SETAASA

Enable `setaasa_enable` on each participating `i3c_responder_if` and set its legal I²C static address before starting traffic. An eligible target with no dynamic address adopts its static address when it receives a valid broadcast SETAASA (29h). A target that already has a dynamic address retains it. The payload is empty. A data byte or parity error prevents assignment. The command changes neither the target's identity nor its event enables.

Use `assign_static_addresses` or `i3c_setaasa_seq` on a bus whose entire participating roster is known. Supply each candidate's static address and expected 48-bit PID in the same order, and mark existing allocations and legacy target addresses in `occupied`. The service rejects duplicate addresses or PIDs, illegal addresses, and conflicts with occupied or tracked group addresses before sending the broadcast.

The address ACK covers the broadcast header. After an ACK, the controller reserves every candidate address and queries PID, BCR and DCR using the grouped identity service. The `confirmed` mask includes only addresses returning the expected PID. The identity and code queues follow input order. Code 8 marks a PID mismatch, and the aggregate status is 8 if a mismatch is the only failure. The reserved mask includes candidates with incomplete or unsuccessful readback because the broadcast may already have changed their addresses.

The passive transfer's `is_setaasa()` recognizes the acknowledged, parity-valid broadcast. Individual target assignments are inferred only from subsequent identity traffic. Use ENTDAA for targets that have no applicable static address or when the participating SETAASA roster is unknown.

[MIPI I3C Basic 1.2 §4.3.7.3.21](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=147)

Runtime qualification remains NOT_RUN.
