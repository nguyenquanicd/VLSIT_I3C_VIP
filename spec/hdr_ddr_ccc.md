# HDR-DDR Common Command Codes

The controller interface task `hdr_ddr_ccc_chain` sends single-lane HDR-DDR CCCs using the framing in [MIPI I3C Basic v1.2, section 6.2.3.3.1](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=271). It accepts one or more CCCs per HDR session. Pass the CCC opcode, its Defining Byte (zero if unused), and the logical payload for each broadcast or addressed segment. Select commands permitted in HDR-DDR and check support with GETCAPS Format 1 (GETCAP4 bit 0) or the bench's target capability configuration before sending them.

For a Broadcast CCC, supply `broadcast_data` and leave `endpoints` empty. For a Direct CCC, leave `broadcast_data` empty and supply an ordered queue of endpoints. A write endpoint takes a logical byte queue, including an empty queue for a zero-byte command. A read endpoint takes the exact response byte count and an empty data queue. Group addresses can select writes. Reads select individual targets. A write to a group may be acknowledged by any accepting member.

The controller sends the broadcast-address Indicator, command and Defining Byte first. For Direct CCCs it closes the Indicator with CRC, then sends each Selector after an HDR Restart. Odd payload lengths are padded with a zero byte. A zero-byte Direct Write uses a full zero Data Word. Read results omit padding after checking it. Each accepted segment uses HDR-DDR parity and CRC-5. The selected Target's ENDXFER settings can control early termination where negotiated through the interface.

The next CCC in the queue starts with HDR Restart and a new Indicator. With `end_with_marker=0`, the last CCC ends with HDR Exit. With `end_with_marker=1`, the controller sends the CRC-protected `1f00h` end marker, then exits or sends the supplied `following` private transactions. Set each private transaction's flow-control flags to the settings already negotiated with its target. Choose `restart_ticks` in reference-clock periods to meet the bus timing requirements.

Results include the phase, address, opcode, direction, status and read data. The controller retries a standard GET command once after a Selector NACK and reports both attempts. A final Selector NACK records status 6 and leaves the remaining Selectors eligible to run. Other segment errors end the chain. Successful reads return the logical bytes.

~~~systemverilog
import i3c_topology_pkg::*;

ddr_ccc_endpoint_t endpoint;
ddr_ccc_t command;
ddr_ccc_t commands[$];
ddr_private_t following[$];
ddr_ccc_result_t results[$];
int unsigned status;

// Direct GETBCR from a target with HDR-DDR CCC support.
endpoint = '{address: 7'h24, read_en: 1, data: {}, read_bytes: 1};
command = '{opcode: 8'h8e, defining_byte: 0, broadcast_data: {}, endpoints: {}};
command.endpoints.push_back(endpoint);
commands.push_back(command);
controller.hdr_ddr_ccc_chain(commands, 0, following, 2, results, status);
~~~

## Target

Set `enable_hdr` and `hdr_ddr_ccc_enable` on the responder before enabling the service. GETCAPS Format 1 advertises this combination in GETCAP4 bit 0. The responder acknowledges a valid Indicator, caches Direct CCCs after validating the Indicator CRC, and accepts subsequent Selectors for its assigned address or an eligible write group. It recognizes a new Indicator, the `1f00h` end marker and HDR Exit. After a valid end marker, the same HDR session can carry private HDR-DDR traffic. Configure `hdr_ddr_boundary_min_hold` in time units to reject shorter Restart and Exit candidates if needed.

The built-in dispatch uses the same target state as SDR for event enables, activity hints, transfer limits, ENDXFER, identity and status queries, reset actions, group membership, bridge and routing tables, topology and exchange timing. Feature-specific options still control whether the target handles those commands. SETBUSCON may use `hdr_ddr_bus_context_data_bytes` to specify the number of bytes following a context selector. Length, padding, parity and CRC checks finish before write-side changes.

Use `register_hdr_ddr_ccc_write` for a bench-defined fixed-length command and `register_hdr_ddr_ccc_read` for its repeated read response. Register only commands allowed in HDR-DDR and supported in SDR by the bench's target profile. A custom registration for an opcode and Defining Byte takes precedence over built-in dispatch for that direction. The write registration can enable group addressing. Set `hdr_ddr_ccc_max_bytes` to bound the logical payload.

The responder request mailbox reports HDR-DDR CCCs with `meta[31:8]` equal to `24'h200001`, the opcode in `meta[7:0]`, the on-wire Command Word in `id[15:0]`, and the Defining Byte and phase in `side[0]` and `side[1]`. Successful requests carry logical bytes with padding removed.

## Passive monitor

After the SDR sampler detects ENTHDR0, the UVM monitor observes both SCL edges and separates segments at HDR Restart and Exit. It reports `hdr_ddr_phase`, `observed_ccc`, `observed_defining`, ACK/NACK, termination, parity and CRC. A valid Direct Indicator supplies the opcode and Defining Byte for subsequent Selectors. A valid end marker returns the decoder to private HDR-DDR while staying in the session.

`words` retains the 16-bit wire Data Words. Call `get_hdr_ddr_ccc_payload` to skip the Indicator's command word and retrieve payload bytes from a complete successful segment. Pass the expected logical byte count to validate and remove padding. With `track_addresses` enabled, the monitor also uses successful group, topology and identity CCC observations to update its inventory. Set `hdr_ddr_boundary_min_hold` on the monitor configuration to filter shorter boundary candidates if needed.

## MLANE in HDR-DDR

Set `mlane_enabled` on the target to use its HDR-BT lane configuration through an HDR-DDR CCC. The control exchange uses the single HDR-DDR data lane. The configuration applies to subsequent HDR-BT traffic.

- For Broadcast Set, use `MLANE_BCAST` and pass the logical payload in `broadcast_data`.
- For Direct Set, use `MLANE_DIRECT` with write endpoints. Defining Byte `ML_HDR_BT` takes one format byte. For a group address, use a format and coding supported by every member, and enable separate group configurations on each target.
- For Reset ML, use Defining Byte `ML_RESET` with an empty logical payload on Broadcast or Direct Set to a dynamic address. Reset selects the default format for the target and its configured groups.
- For Direct Get, use `MLANE_DIRECT` with read endpoints and Defining Byte `ML_FORMATS`, `ML_HDR_BT`, `ML_GROUP_CAPS` or `ML_GROUP_REPORT`. Set `read_bytes` to the expected logical response length. The read uses HDR-DDR framing and does not perform the SDR additional-lane probe.

The responder changes lane configuration after the CCC passes length, parity and CRC checks. The monitor checks MLANE payload lengths and padding, including the zero Data Word used for a zero-byte Direct Set.

Use SDR for GETPID and other CCCs prohibited in HDR mode. Runtime qualification is deferred.
