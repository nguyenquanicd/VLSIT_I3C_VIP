# I3C · i3c_vip

**Development preview · NOT_RUN · no approved gates**

SDR private multi-byte writes, assigned-address reads with T-bit termination, broadcast write CCC payloads. Deferred scope includes No ENTDAA, HDR, in-band interrupt handling, direct CCC or legacy arbitration.

[Draft contract](spec/i3c_vip_spec.md) · [Interface and transfer task](hdl/i3c_if.sv) · [Active example](examples/quickstart/i3c_quickstart.sv) · [Passive example](examples/passive/i3c_passive.sv)

Compile UVM first and expose its macro headers. From this root use sim/quickstart.f or sim/passive.f. From an external directory use `python /path/to/sim/run.py quickstart vlog -sv +incdir+/path/to/uvm/src` with UVM mapped. Instantiate i3c_if(clk,rst_n) in your top, connect the peer pins, create the example environment in your test and set its virtual interface using the vif key. The active example issues one default request. The passive environment relies on the enclosing test for phase duration.

The sample stream is agent.monitor.samples. The item test checks constructor defaults only. No simulation, interoperability, coverage closure or release claim.

[Checker](hdl/i3c_checker.sv) · [Preview configuration](spec/vip_config.json) · [Parent catalog](https://github.com/nguyenquanicd/VLSIT_OPEN_VIP_CORE)

The preview configuration documents the source interface. It has not been approved as a flow input. The self-test covers item construction only. The shared base snapshot comes from VLSIT_ASIC_VIP_DESIGN_AI_FLOW d27f1da35e6d.

## Extended transfers

[Block API, protocol options and limitations](spec/block_api.md) · Development source, verification deferred.
