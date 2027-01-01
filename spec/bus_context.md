# SDR bus context announcements

Call set_bus_context on i3c_if with the context byte and any data bytes defined by the selected profile. The task sends broadcast SETBUSCON (0Ch) in SDR. Call the task once per context in the desired order when layering a revision and a higher-level profile. The ACK reports the broadcast address acknowledgment.

Configure supported_bus_contexts on each responder before starting it. A valid announcement sets the corresponding bit in active_bus_contexts when the target recognizes the context. The bitmap supports simultaneous contexts. Target Reset actions that reset state and interface reset clear it. The responder request notice exposes the CCC and its payload, including any profile-specific data bytes. Apply profile-specific behavior in the testbench.

Call get_bus_context on a passive i3c_transfer to retrieve the context and optional bytes from an acknowledged, parity-valid SDR transaction. The monitor marks a SETBUSCON command with a missing context byte malformed.

```systemverilog
bit ack;
target.supported_bus_contexts[8'h12] = 1;
controller.set_bus_context(8'h12, {}, ack);
```

See [MIPI I3C Basic v1.2 SETBUSCON](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=159) and the [MIPI context byte registry](https://www.mipi.org/mipi_i3c_bus_context_byte_values_public.html).

Runtime qualification remains NOT_RUN.
