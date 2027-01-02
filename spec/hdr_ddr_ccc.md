# HDR-DDR Common Command Codes

The controller interface task `hdr_ddr_ccc_chain` sends single-lane HDR-DDR CCCs using the framing in [MIPI I3C Basic v1.2, section 6.2.3.3.1](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=271). It accepts one or more CCCs per HDR session. Pass the CCC opcode, its Defining Byte (zero if unused), and the logical payload for each broadcast or addressed segment. Select commands permitted in HDR-DDR and check support with GETCAPS Format 1 (GETCAP4 bit 0) or the bench's target capability configuration before sending them.

For a Broadcast CCC, supply `broadcast_data` and leave `endpoints` empty. For a Direct CCC, leave `broadcast_data` empty and supply an ordered queue of endpoints. A write endpoint takes a logical byte queue, including an empty queue for a zero-byte command. A read endpoint takes the exact response byte count and an empty data queue. Group addresses can select writes. Reads select individual targets. A write to a group may be acknowledged by any accepting member.

The controller sends the broadcast-address Indicator, command and Defining Byte first. For Direct CCCs it closes the Indicator with CRC, then sends each Selector after an HDR Restart. Odd payload lengths are padded with a zero byte. A zero-byte Direct Write uses a full zero Data Word. Read results omit padding after checking it. Each accepted segment uses HDR-DDR parity and CRC-5. The selected Target's ENDXFER settings can control early termination where negotiated through the interface.

The next CCC in the queue starts with HDR Restart and a new Indicator. With `end_with_marker=0`, the last CCC ends with HDR Exit. With `end_with_marker=1`, the controller sends the CRC-protected `1f00h` end marker, then exits or sends the supplied `following` private transactions. Set each private transaction's flow-control flags to the settings already negotiated with its target. Choose `restart_ticks` in reference-clock periods to meet the bus timing requirements.

Results include the phase, address, opcode, direction, status and read data. A Selector NACK records status 6 and leaves the remaining Selectors eligible to run. Other segment errors end the chain. The aggregate status is zero only if all attempted phases succeed. The byte result is populated for successful reads.

~~~systemverilog
import i3c_topology_pkg::*;

ddr_ccc_endpoint_t endpoint;
ddr_ccc_t command;
ddr_ccc_t commands[$];
ddr_private_t following[$];
ddr_ccc_result_t results[$];
int unsigned status;

// Direct GETPID from a target with HDR-DDR CCC support.
endpoint = '{address: 7'h24, read_en: 1, data: {}, read_bytes: 6};
command = '{opcode: 8'h8d, defining_byte: 0, broadcast_data: {}, endpoints: {}};
command.endpoints.push_back(endpoint);
commands.push_back(command);
controller.hdr_ddr_ccc_chain(commands, 0, following, 2, results, status);
~~~

The controller task is available for stimulus against an external HDR-DDR CCC target. The VIP responder's CCC dispatch and the passive monitor's HDR-DDR CCC decoding are pending. Runtime qualification is deferred.
