# Target information CCCs in HDR-BT

Use hdr_bt_ccc with a dynamic address for GETPID, GETBCR, GETDCR, GETSTATUS, GETCAPS, or GETMXDS. With the default defining byte zero, the commands return the provisioned ID, characteristics, status, capabilities, or speed fields. Enable GETSTATUS or configure a controller-capable responder to return status. The shared responder returns BCR and DCR from its existing configuration and clears the standard protocol-error status after a verified complete GETSTATUS. See [MIPI I3C Basic Table 75](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=239).

Pass defining_byte 91h to select PRECR, CRCAPS, or CRHDLY for a controller-capable target that advertises the corresponding support. Both controller and passive monitor take the defining byte from the HDR-BT Indicator. GETCAP3 reports GETSTATUS and GETCAPS defining-byte support in bits 4 and 3, respectively. Handoff preparation checks the GETCAPS flag in bit 3 before requesting CRCAPS. See [MIPI I3C Basic GETCAPS capability fields](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=225).

For GETCAPS, defining byte 5Ah selects the four-byte [fixed test pattern](bus_test_modes.md#fixed-test-pattern) when the responder has enabled TESTPAT.

## Identity readback

`hdr_bt_identity(address, format, cycle_budget_per_ccc, pattern_hold, identity, status)` issues GETPID in SDR and GETBCR and GETDCR as HDR-BT Direct CCCs. Hold controller ownership and keep the target address stable across the three transactions. GETPID returns six bytes, most significant first. I3C Basic v1.2 Table 76 limits GETPID to SDR. If ENTDAA established a random test-mode PID for the active address, the response returns that PID. GETBCR and GETDCR each return one logical byte with zero padding on the wire. The helper publishes the PID/BCR/DCR tuple in bits 63:16, 15:8 and 7:0 respectively, after all three segments complete successfully. For multiple addresses, `hdr_bt_ccc` can send GETBCR or GETDCR to several endpoints in the same HDR session.

Enable `track_addresses` and `decode_hdr_bt` in the passive monitor to use these reads for dynamic address inventory. Only complete replies with verified CRC contribute. GETPID starts a readback set. When PID, BCR and DCR are present, the monitor applies the same confirmation and conflict rules as it does to SDR. [MIPI I3C Basic v1.2, GETPID](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=125)

## Virtual Target capabilities

Send `GETCAPS` with defining byte `VTCAPS` (93h) to the dynamic address of an HDR-BT-capable Bridge or Routing Manager. The responder sends its VTCAP1 and VTCAP2 bytes as one protected wire pair. The monitor returns the decoded fields through `get_virtual_caps` after a complete, CRC-verified read. A zero second byte represents default VTCAP2 fields whether supplied by the peer or used to pad a single-byte response. Discover SDR-only private aliases through [SDR VTCAPS](virtual_caps.md).

The wire transport sends complete byte pairs and includes the padding in its CRC. A one-byte GETBCR, GETDCR or CRHDLY response returns one logical byte in the result. GETMXDS returns two or five logical bytes. GETCAPS can expose a zero second CRCAPS byte when the sender emits one meaningful byte and a pad. CRCAP2 zero indicates that the optional flags are clear. Use get_status_word and get_handoff_preparation on passive transfer items to read verified responses.

~~~systemverilog

  import i3c_hdr_bt_pkg::*;
  task automatic query_secondary(virtual i3c_if host,
       output bt_message_results_t results,output bt_status_t status);
    bt_ccc_endpoints_t targets;
    targets.push_back('{7'h10,8'h00,16'h0000});
    host.hdr_bt_ccc(8'h90,8'h00,targets,{},30000,40ns,results,status,{},'0,8'h91);
  endtask

  task automatic query_bcr(virtual i3c_if host,
       output bt_message_results_t results,output bt_status_t status);
    bt_ccc_endpoints_t targets;
    targets.push_back('{7'h10,8'h00,16'h0000});
    host.hdr_bt_ccc(8'h8e,8'h00,targets,{},30000,40ns,results,status);
  endtask

~~~

Runtime qualification remains NOT_RUN.
