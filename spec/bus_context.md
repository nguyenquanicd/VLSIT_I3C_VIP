# SDR bus context announcements

Call set_bus_context on i3c_if with the context byte and any data bytes defined by the selected profile. The task sends broadcast SETBUSCON (0Ch) in SDR. Call the task once per context in the desired order when layering a revision and a higher-level profile. The ACK reports the broadcast address acknowledgment.

Configure supported_bus_contexts on each responder before starting it. A valid announcement sets the corresponding bit in active_bus_contexts when the target recognizes the context. The bitmap supports simultaneous contexts. Target Reset actions that reset state and interface reset clear it. The responder request notice exposes the CCC and its payload, including any profile-specific data bytes. Apply profile-specific behavior in the testbench.

Call get_bus_context on a passive i3c_transfer to retrieve the context and optional bytes from an acknowledged, parity-valid SDR transaction. The monitor marks a SETBUSCON command with a missing context byte malformed.

```systemverilog
bit ack;
target.supported_bus_contexts[8'h12] = 1;
controller.set_bus_context(8'h12, {}, ack);
```

See [MIPI I3C Basic v1.2 SETBUSCON](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=159) and the [MIPI context byte registry](https://www.mipi.org/mipi_i3c_bus_context_byte_values_public.html).

Runtime qualification remains NOT_RUN.

## HDR-BT broadcast context

Pass SETBUSCON to hdr_bt_ccc with one broadcast endpoint (7Eh) and one payload. The payload starts with the context byte followed by the bytes defined by its profile. Its data goes in HDR-BT CCC Data Blocks. The controller adds a final zero byte if needed to fill the last wire pair.

Before serving, specify the number of optional profile bytes in hdr_bt_bus_context_data_bytes for each supported context that carries data. The default count is zero. The responder uses the count to validate the payload and remove padding before setting the same active_bus_contexts bit used by SDR. For an unsupported context, the responder leaves the bitmap untouched and its raw request notice retains the wire bytes.

For an HDR-BT transfer, get_bus_context takes the expected number of profile bytes as its optional third argument. Pass zero or omit it for context-only announcements. The helper returns the logical profile bytes from a CRC-verified, non-terminated broadcast. The transfer's raw words retain wire padding for diagnostics.

```systemverilog
import i3c_topology_pkg::*;
import i3c_hdr_bt_pkg::*;

task automatic broadcast_context(virtual i3c_if controller,
    input octet_t coding_format,output bt_message_results_t results,output bt_status_t status);
  bt_ccc_endpoints_t endpoints;
  bt_ccc_payloads_t payloads;
  bt_bytes_t context_bytes;
  endpoints.push_back('{7'h7e, coding_format, 16'd0});
  context_bytes.push_back(8'h12);
  payloads.push_back(context_bytes);
  controller.hdr_bt_ccc(SETBUSCON,coding_format,endpoints,{},30000,40ns,results,status,payloads);
endtask
```

See [MIPI I3C Basic v1.2 Table 75](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=240) and the [HDR-BT CCC framing](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=336).

Runtime qualification remains NOT_RUN.
