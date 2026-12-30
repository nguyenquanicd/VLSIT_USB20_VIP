// SPDX-License-Identifier: Apache-2.0

// Feed successive time [ns], D+ [V], D- [V] samples from a scope or analog model.
interface usb20_trace_if;
  timeunit 1ns; timeprecision 1ps;
  real dp_v,dm_v,difference_v,peak_v,common_v;
  real threshold_v=0.2,idle_v=0.1;
  logic dp,dm;
  realtime last_cross_ns,interval_ns;
  int crossings;
  task automatic replay(input string path,output int status);
    int fd,rc,sign,previous;
    realtime t,prior_t,crossing;
    real p,m,prior_diff;
    bit started,have_cross;
    fd=$fopen(path,"r"); status=1;
    if(!fd) return;
    crossings=0; previous=0; peak_v=0; interval_ns=0;
    forever begin
      rc=$fscanf(fd,"%f %f %f",t,p,m);
      if(rc==-1) begin status=started?0:1; break; end
      if(rc!=3 || (started && t<=prior_t)) begin status=2; break; end
      if(started) #(t-prior_t);
      dp_v=p; dm_v=m; difference_v=p-m; common_v=(p+m)*0.5;
      if(difference_v>peak_v) peak_v=difference_v;
      if(-difference_v>peak_v) peak_v=-difference_v;
      sign=difference_v>0?1:difference_v<0?-1:0;
      if(sign && previous && sign!=previous) begin
        crossing=prior_t-prior_diff*(t-prior_t)/(difference_v-prior_diff);
        if(have_cross) interval_ns=crossing-last_cross_ns;
        last_cross_ns=crossing; have_cross=1; crossings++;
      end
      if(p<idle_v && m<idle_v) begin {dp,dm}=0; previous=0; have_cross=0; end
      else begin
        if(sign) previous=sign;
        if(difference_v>=threshold_v) {dp,dm}=2'b10;
        else if(difference_v<=-threshold_v) {dp,dm}=2'b01;
        else {dp,dm}='x;
      end
      started=1; prior_diff=difference_v; prior_t=t;
    end
    $fclose(fd);
  endtask
endinterface
