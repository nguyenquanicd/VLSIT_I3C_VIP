# I3C SDR Virtual Target discovery

The Bridge and Routing Device responders advertise the Virtual Target bit in the manager's BCR and in the BCR returned by each configured nonzero endpoint address. The manager reports the same BCR during ENTDAA. Once the controller has assigned or configured the desired address, read GETCAPS with defining byte `93h` using `i3c_if.read_virtual_caps` or `i3c_read_virtual_caps_seq`.

~~~systemverilog
import i3c_topology_pkg::*;

virtual_caps_t caps;
int unsigned status;
host.read_virtual_caps(7'h33,caps,status);
if(status || caps.target_type!=3)
  $fatal(1,"Expected a routing target");
~~~

The decoder accepts one or two bytes and reports whether VTCAP2 was present. The responder's bridge functions report type 1 and its routing functions report type 3. If one responder enables both functions, the manager reports type 3 and the endpoint addresses report their own function type. The two-byte response reports address remapping. Bench applications supply the downstream behavior documented for [Bridge Targets](bridge_targets.md) and the [Routing Device](routing_device.md). With address tracking enabled, the passive transfer accessor `get_virtual_caps` checks the addressed segment and returns the decoded capability fields.

## Detect shared peripheral logic

Set both `target_reset_enable` and `virtual_detect_enable` on the responder before starting traffic to advertise and enable shared detection. Set the flag through `set_virtual_detect(address,1,ack)` on the manager or any configured virtual address. Read it through `rstact_read(other_address,VIRTUAL_DETECT,value,status)` at another address to detect a shared responder. Read selector `84h` through the same API to query support at the addressed Target.

Set selector `00h` using `set_virtual_detect(address,0,ack)` to clear the flag. A Broadcast RSTACT with selector `00h` also clears it. Selector `04h` leaves any pending Target Reset action untouched. Detection traffic and any operation that changes the shared flag stay out of the responder application mailbox. The passive monitor still sees the transactions on the bus.

Runtime qualification remains NOT_RUN.

[MIPI I3C Basic v1.2, VTCAPS](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=226) · [Virtual Target Detect](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=153)
