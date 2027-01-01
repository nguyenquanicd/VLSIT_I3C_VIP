# MLANE queries in HDR-BT

Pass MLANE_DIRECT to hdr_bt_ccc with one or more assigned dynamic addresses. Set each endpoint's format to its active HDR-BT format, and pass a defining byte from the table below. Each result for a successful selector contains the logical response bytes. Read budget and CRC processing include the last wire pair. The target reuses the response data defined for SDR MLANE, with HDR-BT packing and CRC.

| Defining byte | Response | Target prerequisite |
| --- | --- | --- |
| ML_FORMATS | Mode and supported format byte pairs | MLANE enabled |
| ML_HDR_BT | Current unicast HDR-BT format byte | MLANE enabled |
| ML_GROUP_CAPS | Group MLANE capability and assigned group count | MLANE enabled and group capacity configured |
| ML_GROUP_REPORT | Slot count followed by group address, mode and format triples | Separate group MLANE enabled |

The passive monitor publishes the opcode, defining byte and decoded response bytes. For single-byte and odd-length group responses, the controller and monitor remove only a zero-valued trailing wire pad. The count of logical group report bytes follows the one-byte header and three-byte entries. The existing SDR MLANE services configure the lane count and coding.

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
