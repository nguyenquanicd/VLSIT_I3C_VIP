# Passive HDR-BT monitoring and group inventory

Set decode_hdr_bt and track_addresses on i3c_cfg. Select hdr_bt_bus_format for the current bus coding and connect the passive controller interface to the resolved SCL and SDA pins. Connect lanes 1 through 3 to hdr_bt_sda_in wherever they are used. The monitor recognizes ENTHDR3 on its SDR path, then samples resolved SCL edges and SDA. It delimits each message with HDR Restart or HDR Exit and returns to SDR at Exit. See the [HDR-BT framing overview](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=316).

The configured coding determines the header lane count. The decoder uses common packing for broadcast CCC bodies and resolves other body widths from uniquely valid block boundaries and CRC. It publishes HDR-BT transfers with address, command, read direction, status, and format where known. Words carry one decoded byte per entry. For Direct CCCs the monitor retains the Indicator's opcode and defining byte across Restart and associates them with the Selector. A matching checksum without a receiver verification is reported separately.

An observed SETGRPA adds the target to the group after a verified CRC. Directed RSTGRPA updates an addressed target or group after an observed ACK, and broadcast RSTGRPA clears the observed group table. A later write in the same session sees that table. Aggregated acknowledgement provides bus-level evidence only. A lost observation that could contain a group change clears the table to avoid presenting stale membership. See the [MIPI HDR-BT CCC framing](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=336).

hdr_bt_max_edges bounds the capture for each message. decode_limit bounds inactivity in monitor-clock cycles. An inactivity timeout leaves the decoder waiting for HDR Exit or reset. Configure the coding before each capture session. The monitor uses resolved digital edges and does not infer target pin ownership or analog timing.

~~~systemverilog

  import i3c_vip_pkg::*;
  task automatic configure(virtual i3c_if bus, i3c_cfg cfg);
    cfg.vif=bus;
    cfg.track_addresses=1;
    cfg.decode_hdr_bt=1;
    cfg.hdr_bt_bus_format=8'h00;
  endtask
  function automatic bit inspect(i3c_transfer item,output logic [31:0] command);
    command=item.hdr_bt_command;
    return item.hdr_bt && item.hdr_bt_status==i3c_hdr_bt_pkg::BT_OK;
  endfunction

~~~

Runtime qualification remains NOT_RUN.

## HDR-BT target information queries

See [HDR-BT target information queries](hdr_bt_queries.md). Runtime qualification remains NOT_RUN.
