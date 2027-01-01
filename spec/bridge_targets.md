# I3C Basic SDR bridge targets

Enable `bridge_enable` on a responder before calling `serve()`. Give the bridge its own dynamic address through the normal address-assignment flow. Send the optional directed SETBRGTGT CCC at that address using `i3c_if.set_bridge_targets` or `i3c_set_bridge_targets_seq`.

~~~systemverilog
import i3c_topology_pkg::*;

bridge_targets_t targets;
int unsigned status;
targets.push_back('{7'h32,16'h1001});
targets.push_back('{7'h00,16'h2002});
host.set_bridge_targets(7'h30,targets,status);
~~~

Each entry carries a seven-bit dynamic address and a 16-bit endpoint ID. Address zero identifies a legacy I²C endpoint and can appear more than once with distinct IDs. Assign unused dynamic addresses and keep endpoint IDs unique within the bridge. The application supplies the meaning of the endpoint IDs. An empty list removes all entries in this VIP. The controller reports status 0 after the directed address ACK and transfer completion, 1 for invalid inputs or bus state, and 2 for a NACK. SDR byte parity protects the payload. Use `snapshot_bridge_targets` on the responder to inspect the committed list independently of the bus ACK.

The bridge installs the entire list after a complete directed segment. Invalid parity, count, reserved address encoding, repeated nonzero address or repeated ID preserves the previous list. Pin reset, RSTDAA or a Target Reset action that clears the bridge address also clears its endpoint list.

The responder accepts SDR private transfers to registered nonzero addresses and reports the endpoint ID in the request's first `side` entry. Prepost read data with the existing SDR address-keyed policy, using `{1'b0,8'h00,endpoint_address}` as the key. Alternatively, the existing reply mailbox supplies read data. The application handles downstream behavior using the endpoint ID; legacy zero-address entries are inventory records. The bridge's own address handles SETBRGTGT. Endpoint aliases support private SDR reads and writes. Hold the bridge configuration stable while serving traffic.

With `track_addresses` enabled, use `i3c_transfer.get_bridge_targets` on the passive addressed segment. It decodes a valid payload after checking the directed CCC context, header ACK and parity. A passive observation reports the wire request.

## HDR-BT configuration

For an HDR-BT-capable Bridge Manager, enable `hdr_bt_enable` and `hdr_bt_ccc_enable` with `bridge_enable`. Send opcode `SETBRGTGT` through `i3c_if.hdr_bt_ccc` to the manager's dynamic address. Supply one logical payload per endpoint in `ccc_payloads`, with the count first, followed by each encoded address and the two ID bytes. For the SDR example's target list, the corresponding payload bytes are `02 64 10 01 00 20 02`. The controller adds the final zero pad and covers it with CRC. Use the manager's configured endpoint format and supply other occupied addresses when known.

The manager validates the entire payload before asserting the verification ACK, then installs the table at the end of the verified addressed frame. A bad CRC or malformed table leaves the old table available. The passive accessor returns the logical rows from a CRC-verified HDR-BT frame. Use SDR for private endpoint traffic in this profile.

Runtime qualification remains NOT_RUN.

[MIPI I3C Basic v1.2, Set Bridge Targets](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=135) · [CCCs permitted in HDR modes](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=240)
