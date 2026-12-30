class i3c_st_test_base;
  static function void check_defaults();
    i3c_item item=new();
    if (!i3c_counterpart::matches(item)) $fatal(1,"Default request changed");
  endfunction
endclass
