# Managed HDR-BT reads with controller-driven SCL

Use hdr_bt_read with a dynamic address, a negotiated HDR-BT format and a positive even byte limit. The controller checks capabilities, issues ENTHDR3, sends the Header, and drives SCL while the target returns Data and CRC Blocks. HDR-BT group addresses remain write-only. On a valid checksum the controller drives the verification slot low, then sends HDR Exit and STOP. See the [MIPI I3C Basic HDR-BT read flow](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=357).

Prepare the target with post_hdr_bt_read using its dynamic address, the full 32-bit command and a nonempty even-length payload. A matching prepared response is consumed when the target accepts the read Header. A missing response results in NACK. Set initial_delays for a bounded run of Data Block Delay bytes when the controller permits delay. The caller chooses a count compatible with the configured HDR-BT timing. All active additional lanes need resolved bidirectional wiring. In the write adapter example, also drive SDA lanes 1 through 3 from the responder's hdr_bt_sda_out using its hdr_bt_sda_oe as enables.

Set allow_delay and optionally max_delay_bytes to control delay tolerance. A zero delay budget disables delays in the Header. After the configured number of consecutive delay bytes, the controller terminates at the next Transition_Control opportunity. The same mechanism terminates when the byte limit has already been reached and the target offers another block. If the last accepted block extends past the requested limit, the controller clocks and checks the complete block, returns only the requested prefix, and reports BT_READ_LIMIT. BT_TERMINATED indicates a CRC-verified early termination at a block boundary. The [MIPI clarification on dual-lane termination](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=93) explains why the termination slot uses the sampled bus values for checksum input.

Target notifications use the existing metadata 40000023h with write cleared for reads. Use the chain service to combine reads and writes in one HDR session. HDR-mode CCC scheduling remains open.

~~~systemverilog

  import i3c_hdr_bt_pkg::*;
  import i3c_topology_pkg::*;

  task automatic preload(virtual i3c_responder_if target,input address_t address,
                         input logic [31:0] command);
    bt_bytes_t data_bytes;
    data_bytes='{8'h11,8'h22,8'h33,8'h44};
    if(!target.post_hdr_bt_read(address,command,data_bytes,2))
      $error("Invalid HDR-BT read payload");
  endtask

  task automatic read_target(virtual i3c_if host,input address_t address,
      input octet_t format,input logic [31:0] command,
      output bt_bytes_t data_bytes,output bt_status_t status);
    host.hdr_bt_read(address,format,command,1,1,32,30000,40ns,data_bytes,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## HDR-BT restart chains

See [Chain I3C HDR-BT reads and writes through HDR Restart](hdr_bt_chain.md). Runtime qualification remains NOT_RUN.

## HDR-BT target-driven SCL

See [HDR-BT reads with target-driven SCL](hdr_bt_target_clock.md). Runtime qualification remains NOT_RUN.
