# MLANE Set and Get in HDR-BT

Pass MLANE_DIRECT to hdr_bt_ccc with one or more assigned dynamic addresses. Set each endpoint's format to its active HDR-BT format, and pass a defining byte from the table below. Each result for a successful selector contains the logical response bytes. Read budget and CRC processing include the last wire pair. The target reuses the response data defined for SDR MLANE, with HDR-BT packing and CRC.

| Defining byte | Response | Target prerequisite |
| --- | --- | --- |
| ML_FORMATS | Mode and supported format byte pairs | MLANE enabled |
| ML_HDR_BT | Current unicast HDR-BT format byte | MLANE enabled |
| ML_GROUP_CAPS | Group MLANE capability and assigned group count | MLANE enabled and group capacity configured |
| ML_GROUP_REPORT | Slot count followed by group address, mode and format triples | Separate group MLANE enabled |

The passive monitor publishes the opcode, defining byte and decoded response bytes. For single-byte and odd-length group responses, the controller and monitor remove only a zero-valued trailing wire pad. The count of logical group report bytes follows the one-byte header and three-byte entries.

## Configure or reset the format

For Broadcast Set, pass `MLANE_BCAST` with one broadcast endpoint and Defining Byte `ML_HDR_BT`. Pass its new format as a one-byte entry in `ccc_payloads`. Use the current common coding for the command. All participating targets must support the new common format.

For Direct Set, pass `MLANE_DIRECT` and Defining Byte `ML_HDR_BT` with one payload entry per endpoint. A one-byte entry writes the format. An empty entry reads the active format at that endpoint. Supply the format in use when each Selector is sent. If a preceding Set changes the lane count with the same coding, pass the updated format for a later segment to that address. For a group Set, the controller checks separate group configuration support and requested format support on each member.

Use `ML_RESET` without payload to reset the unicast and associated group formats to their defaults. Reset can be broadcast or directed to a dynamic address. The header-only reset completes at Restart or Exit. A Set carrying a format byte uses a Data Block with a zero pad and a CRC Block. The target validates both bytes and the CRC before changing its configuration. A change to common header coding ends the HDR session. Use the new coding when entering HDR-BT again.

The passive monitor exposes the logical format byte or the empty Reset payload. It validates the Set length and padding separately from Get replies.

```systemverilog
import i3c_topology_pkg::*;
import i3c_hdr_bt_pkg::*;

task automatic read_active_format(virtual i3c_if host,
    input address_t address, input octet_t active_format,
    output bt_message_results_t results, output bt_status_t status);
  bt_ccc_endpoints_t endpoints;
  endpoints.push_back('{address, active_format, 16'd0});
  host.hdr_bt_ccc(MLANE_DIRECT, active_format, endpoints, {}, 30000, 40ns,
                  results, status, {}, '0, ML_HDR_BT);
endtask
```

See [MIPI I3C Basic v1.2 Table 75](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=240) and [section 6.7.4](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=417).

Runtime qualification remains NOT_RUN.
