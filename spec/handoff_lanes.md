# I3C Multi-Lane preparation for Controller handoff

Supply a complete DEFTGTS roster and current DEFGRPA definitions to `prepare_and_handoff_controller_role` on a bus using HDR-BT Multi-Lane. Automatic pass-back uses the same preparation with the roster supplied by the workload or carried forward from the prior Controller.

The target can advertise Multi-Lane management in CRCAP1 bit 2 using `role_caps1[2]` with Controller role capabilities enabled. When the candidate advertises that bit, the active Controller leaves the current lane configuration in place. The system integration supplies compatible lane wiring and formats in that case. If the bit is clear or the CRCAP1 byte is unavailable, the active Controller uses GETCAPS to find HDR-BT Multi-Lane participants in the roster. Their BCR bit 5 must advertise advanced capabilities. It reads each participant's dynamic format and separate group formats. If any uses multiple lanes or an alternate coding, it broadcasts MLANE Reset (defining byte 7Fh). It reads back the affected formats before sending the Controller role offer. The reset preserves Group Address assignments.

`single_lane_confirmed` reports completed lane preparation. `lane_reset_sent` indicates that the broadcast reset was sent. Status 16 reports a lane readback or group roster mismatch. The current Controller retains bus ownership on a preparation error, so a caller can correct its roster or retry. A call with an empty roster or the low-level `handoff_controller_role` API uses caller-managed lane setup.

For Multi-Lane group work during the borrowed role, connect the extra SDA lanes for both controllers and each participating target using the same resolved lanes as HDR-BT, with one output enable per lane. The borrower imports the previous Controller's group membership. Use the normal group MLANE and HDR-BT services while `borrowed_role_work_active` is set.

See [MIPI I3C Basic §6.5.3.3.8](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=370) and [MLANE Reset](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=419).

Runtime qualification remains NOT_RUN.
