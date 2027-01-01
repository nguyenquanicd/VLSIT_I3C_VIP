# Topology announcements in HDR-BT

Call announce_hdr_bt_topology with the same active-controller roster and group definitions as announce_topology. The controller validates the complete announcement before entering HDR-BT. It broadcasts DEFTGTS followed by the supplied DEFGRPA definitions, separated by HDR Restart. Set group_updates_only to send group changes when the receiving controller already has the applicable roster. Supply the active bus coding and a deadline that covers the entire train.

The result queue contains a wire result per attempted broadcast. Broadcast acknowledgment is aggregate, so consult the secondary controller or passive inventory to establish which roster was accepted. The transport includes any final zero pad in the CRC. Receivers use the payload count to validate and remove the pad before applying topology. Enable capture_topology or the existing controller role topology policy on secondary responders, and track_addresses on the passive monitor.

```systemverilog
import i3c_topology_pkg::*;
import i3c_hdr_bt_pkg::*;

task automatic advertise(virtual i3c_if bus,input device_list_t devices,
    input group_list_t groups,input octet_t bus_format,
    output bt_message_results_t results,output bt_status_t status);
  bus.announce_hdr_bt_topology(devices,groups,bus_format,30000,40ns,results,status);
endtask
```

See [MIPI I3C Basic v1.2 HDR CCC scope](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=240), [DEFTGTS](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=118) and [DEFGRPA](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=158).

Runtime qualification remains NOT_RUN.
