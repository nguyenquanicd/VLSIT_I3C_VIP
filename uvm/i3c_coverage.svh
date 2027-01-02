class i3c_coverage extends uvm_subscriber #(i3c_sample);
  `uvm_component_utils(i3c_coverage)
  covergroup pin_cg with function sample(logic drive_bit, logic sense_bit);
    option.per_instance=1;
    drive_cp: coverpoint drive_bit;
    sense_cp: coverpoint sense_bit;
    pair: cross drive_cp,sense_cp;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent); pin_cg=new;
  endfunction
  function void write(i3c_sample t);
    pin_cg.sample(t.scl,t.sda_in);
  endfunction
endclass

class i3c_transfer_coverage extends uvm_subscriber #(i3c_transfer);
  `uvm_component_utils(i3c_transfer_coverage)
  typedef i3c_transfer item_t;
  // COV-I3C-OUTCOME
  covergroup outcomes with function sample(bit aborted,bit malformed);
    option.per_instance=1;
    reset_abort: coverpoint aborted;
    invalid_frame: coverpoint malformed;
  endgroup
  // COV-I3C-MODES
  covergroup modes with function sample(item_t x,int unsigned n);
    option.per_instance=1;
    span: coverpoint n {
      bins zero={0}; bins single={1}; bins short_block={[2:4]};
      bins medium_block={[5:16]}; bins long_block={[17:$]};
    }
    cp_read_en: coverpoint x.read_en { option.auto_bin_max=16; }
    cp_restarted: coverpoint x.restarted { option.auto_bin_max=16; }
    cp_header_ack: coverpoint x.header_ack { option.auto_bin_max=16; }
    cp_hdr: coverpoint x.hdr { option.auto_bin_max=16; }
    cp_terminated: coverpoint x.terminated { option.auto_bin_max=16; }
    cp_rejected: coverpoint x.rejected { option.auto_bin_max=16; }
    cp_has_crc: coverpoint x.has_crc { option.auto_bin_max=16; }
    by_length: cross cp_read_en,span;
    by_restarted: cross cp_read_en,cp_restarted;
    by_header_ack: cross cp_read_en,cp_header_ack;
    by_hdr: cross cp_read_en,cp_hdr;
    by_terminated: cross cp_read_en,cp_terminated;
    by_rejected: cross cp_read_en,cp_rejected;
    by_has_crc: cross cp_read_en,cp_has_crc;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent);
    outcomes=new();
    modes=new();
  endfunction
  virtual function void write(item_t t);
    if(t.dead_bus_candidate) return;
    outcomes.sample(t.aborted_by_reset,t.malformed);
    if(t.aborted_by_reset || t.malformed) return;
    modes.sample(t,t.words.size());
  endfunction
endclass
