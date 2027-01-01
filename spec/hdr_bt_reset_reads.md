# Read I3C reset action and recovery timing in HDR-BT

Use hdr_bt_ccc with RSTACT_DIRECT and one or more assigned dynamic addresses. Put the read selector in defining_byte. Enable target_reset_enable and HDR-BT CCC support on the target. The same responder fields supply both SDR and HDR-BT responses.

| Selector | Response |
| --- | --- |
| 00h, 01h, 02h | Current action or 80h when an action is unset |
| 81h | Encoded peripheral reset recovery time |
| 82h | Encoded whole-target reset recovery time |

Selectors 02h and 82h require whole_target_reset_supported on the target. An unsupported target NACKs its selector. The HDR-BT result exposes the single logical byte after the controller verifies the data and checks the final zero pad. Call get_hdr_bt_reset_action on the passive transaction to retrieve the observed selector and logical byte.

```systemverilog
import i3c_topology_pkg::*;
import i3c_hdr_bt_pkg::*;

task automatic read_peripheral_recovery(virtual i3c_if host,input address_t address,
    input octet_t format,output bt_message_results_t results,output bt_status_t status);
  bt_ccc_endpoints_t endpoints;
  endpoints.push_back('{address,format,16'd0});
  host.hdr_bt_ccc(RSTACT_DIRECT,format,endpoints,{},30000,40ns,results,status,{},'0,8'h81);
endtask
```

This path queries the target. Continue to use the SDR target_reset service for action selection and the reset pattern in the same frame. See [MIPI I3C Basic v1.2 RSTACT](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=150), [HDR CCC scope](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=240) and [the reset sequence](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=174).

Runtime qualification remains NOT_RUN.
