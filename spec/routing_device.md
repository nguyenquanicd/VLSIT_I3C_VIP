# I3C Basic SDR Routing Device

Enable `routing_enable` on the responder and call `allow_route(id)` for each downstream route ID before `serve()`. The active upstream controller sends directed SETROUTE to the Routing Manager's configured static address or assigned dynamic address. Use `i3c_if.set_routes` or `i3c_set_routes_seq`. Supply the route IDs and the unused upstream dynamic addresses for their Routing Target Functions.

~~~systemverilog
import i3c_topology_pkg::*;

routing_entries_t routes;
int unsigned status;
routes.push_back('{7'h33,8'h01,8'hfe});
routes.push_back('{7'h34,8'h02,8'h00});
host.set_routes(7'h30,routes,status);
~~~

Each record carries the Routing Target Function address, its route ID and its initial transaction count. A complete valid list replaces the active set and initializes the counters. An empty list clears that set. Malformed frames, unavailable routes or overlapping addresses preserve the current configuration. Status 0 on the controller reports that the command was sent with address ACK. Status 1 reports invalid inputs or bus state, and 2 reports a NACK. The responder's `snapshot_routes` returns the active configuration and its revision. The bench owns bus arbitration when changing the active controller.

## Upstream route traffic

Each configured route address accepts SDR private writes for the route's application. The responder publishes the received bytes through its request mailbox. The first three entries of `packet.side` hold the route ID, the current eight-bit transaction count and the route configuration revision. A successful write advances the counter modulo 256. Treat a request with a nonzero `code` as rejected. The `route_max_bytes` limit defaults to 4096 per request or result.

After processing the request on the downstream side, the application supplies the encoded response with `queue_route_read_result(id, revision, transaction_count, data)`. The revision must match the current route configuration. Results are queued independently per route. The queue depth defaults to 16 and reads NACK while the addressed queue is empty. An admitted read consumes one result and reports its transaction count in `packet.side`. The upstream controller should request the entire result in one read. If it terminates early, the unused bytes from that result are discarded.

Reconfiguration, RSTDAA and resets that clear the address flush the route and result tables. The application supplies the downstream I3C transport and the encapsulation format used for commands, completions and notifications. The route configuration and upstream SDR request and response handling are part of this VIP.

The passive monitor's `get_routes` method reads a correctly framed SETROUTE addressed segment when SDR address tracking is enabled. It reports the wire configuration request.

## HDR-BT configuration

Enable `hdr_bt_enable` and `hdr_bt_ccc_enable` with `routing_enable`, then use the manager's assigned dynamic address in `i3c_if.hdr_bt_ccc` with opcode `SETROUTE`. Supply the count and the encoded address, route ID and start count for each entry as one logical payload for that manager. The example above uses `02 66 01 FE 68 02 00`. The controller supplies the even-length wire pad when needed. Use the configured HDR-BT endpoint format and exclude conflicting addresses.

The receiver checks the CRC, payload length, padding, route IDs and address conflicts before acknowledging verification and applying the table at frame end. Use the same `get_routes` accessor on a CRC-verified HDR-BT addressed segment. The new settings can then serve SDR private traffic, using the same per-route queues and initial counters as an SDR setup.

Runtime qualification remains NOT_RUN.

[MIPI I3C Basic v1.2, Set Route](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=145) · [CCCs permitted in HDR modes](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=240) · [MIPI Routing Device application note](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-App-Note-Virtual-Devices-Targets-public-edition.pdf#page=47)
