# I3C Basic controller role negotiation

Configure the secondary responder as controller-capable with BCR[7:6] set to 01b and assign a dynamic address before queuing a Controller Role Request. Enable requests with ENEC bit 1 or set reset_role_request_enabled before starting the responder. DISEC bit 1 pauses queued requests. Set role_ready when the secondary is able to accept GETACCCR independently of the CRR enable bit.

queue_role_request uses the same open-drain arbitration and retry queue as IBI and Hot-Join. It sends the dynamic address with RnW clear and has no data payload. Call receive_event with the optional allowed_role mask while the active controller is listening for target-originated STARTs. Existing allow_join and IBI masks can be used in the same call. An ACKed CRR reports status 0 and an empty payload. It leaves the existing controller in charge. See the [MIPI I3C FAQ on target requests](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=32).

With exclusive access to the active controller interface, call offer_controller_role with the selected secondary address. This may follow an ACKed CRR or be initiated by the active controller. The responder NACKs GETACCCR if it is unable to accept. For an accepted read, it sends its dynamic address with odd parity in bit 0, then a terminating T-bit. The active controller checks all these fields before committing with STOP. On an incorrect reply or a deliberate cancellation, the controller sends a repeated START and the broadcast address before STOP. See the [MIPI I3C Basic GETACCCR formats](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=133).

offer_controller_role reports status 0 for a valid reply followed by commit, 1 for invalid arguments, 2 for a header NACK, 3 for bus busy or deadline, 5 for a bad reply or unknown bus sample, 6 for reset, 7 for an intervening arbitration winner, and 9 for deliberate cancellation of a valid reply. When an offer is committed, the responder increments role_offers_committed. Its GETACCCR notification provides the reply in data and the commit flag in side[0]. The passive item helper get_controller_role_reply checks the reply and reports commit or repeated START independently of the responder.

Use commit_offer clear to cancel a valid reply without relinquishing ownership. For a resolved shared bus, use handoff_controller_role to commit the offer and execute the SCL handoff and recovery. The preparation service reads controller capabilities and readiness before making the offer.

~~~systemverilog

  import i3c_vip_pkg::*;

  task automatic request_role(virtual i3c_responder_if peer);
    peer.role_ready=1;
    if(!peer.queue_role_request(2))
      $error("The requester must have an assigned dynamic address and controller capability");
  endtask

  task automatic service_request(virtual i3c_if host,input bit [6:0] candidate,
                                  input bit commit_offer,output int unsigned status);
    bit [127:0] accept_role;
    logic [7:0] header,reply,payload[$];
    accept_role='0;
    accept_role[candidate]=1;
    host.receive_event('0,'0,0,0,2048,header,payload,status,accept_role);
    if(!status && header==={candidate,1'b0})
      host.offer_controller_role(candidate,commit_offer,2048,reply,status);
  endtask

  function automatic bit inspect_offer(i3c_transfer item,output bit committed);
    logic [7:0] reply;
    return item.get_controller_role_reply(reply,committed);
  endfunction

~~~


Runtime qualification remains NOT_RUN.

## Shared controller handoff

See [Hand off resolved I3C controller pins and recover through CE3](shared_handoff.md). Runtime qualification remains NOT_RUN.

## Prepared controller handoff

See [Negotiate I3C secondary readiness and controller handoff delay](handoff_preparation.md). Runtime qualification remains NOT_RUN.

## Automatic controller pass-back

See [Return borrowed I3C controller role to the prior owner](controller_pass_back.md). Runtime qualification remains NOT_RUN.
