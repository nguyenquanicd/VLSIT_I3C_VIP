# Event control and read limits in HDR-BT

Use hdr_bt_ccc with the optional ccc_payloads argument to issue ENEC, DISEC or SETMRL. Supply one logical payload per endpoint. For a broadcast include one endpoint at 7Eh. Directed ENEC and DISEC can address a dynamic or configured group address. GETMRL uses a dynamic address. Use a write to a dynamic address to set an individual read or IBI limit.

ENEC and DISEC accept one event-mask byte. Bit 0 controls IBI, bit 1 controls Controller Role Requests, and bit 3 controls Hot-Join. The HDR and SDR responders share the same event state. SETMRL accepts the two-byte maximum read length, followed optionally by the maximum IBI payload size. A directly addressed responder rejects the third byte when its BCR does not advertise IBI payload support. GETMRL returns two logical bytes, or three when that support is advertised. A responder with length policy enabled shares the limits with the SDR and IBI paths. See the [MIPI I3C Basic SETMRL and GETMRL definition](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=117).

The controller and target pad odd CCC payloads to a wire byte pair. The CRC includes the wire padding, and the receiving command consumes only the meaningful bytes. Managed HDR-BT private reads and writes use the existing length policy. An odd configured write limit can accept a zero pad in the last pair. On a target read truncated to an odd configured limit, the last wire pair contains a zero pad. Generic read results represent wire bytes, so application code interprets the final pair. See the [MIPI guidance for odd lengths](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=69).

~~~systemverilog

  import i3c_hdr_bt_pkg::*;
  task automatic configure_events(virtual i3c_if host,
                                   output bt_message_results_t results,output bt_status_t status);
    bt_ccc_endpoints_t endpoints;
    bt_ccc_payloads_t masks;
    bt_bytes_t mask;
    endpoints.push_back('{7'h10,8'h00,16'h0000});
    mask='{8'h03};
    masks.push_back(mask);
    host.hdr_bt_ccc(8'h80,8'h00,endpoints,{},30000,40ns,results,status,masks);
  endtask

  task automatic write_read_limit(virtual i3c_if host,
                                  output bt_message_results_t results,output bt_status_t status);
    bt_ccc_endpoints_t endpoints;
    bt_ccc_payloads_t payloads;
    bt_bytes_t limit_bytes;
    endpoints.push_back('{7'h10,8'h00,16'h0000});
    limit_bytes='{8'h00,8'h41,8'h04};
    payloads.push_back(limit_bytes);
    host.hdr_bt_ccc(8'h8a,8'h00,endpoints,{},30000,40ns,results,status,payloads);
  endtask

~~~

Runtime qualification remains NOT_RUN.
