#!/system/bin/sh
# kgsl_fence.sh [N]: on the tablet (su), raw ftrace of display-commit fence waits + kgsl GPU jobs (queue, sync,
# submit, retire, preemption) during N open/close cycles (open_close.sh, calc icon). Output /data/local/tmp/kf.txt.
# Analyse on the PC: python3 kgsl_fence.py kf.txt   (BUGS 265)
N=${1:-10}; T=/sys/kernel/tracing/instances/pfence
mkdir -p $T; echo 0 > $T/tracing_on; echo > $T/trace; echo 32768 > $T/buffer_size_kb
for e in dma_fence/dma_fence_wait_start dma_fence/dma_fence_wait_end dma_fence/dma_fence_signaled \
  kgsl/adreno_cmdbatch_queued kgsl/adreno_cmdbatch_submitted kgsl/adreno_cmdbatch_retired kgsl/adreno_cmdbatch_sync \
  kgsl/syncpoint_fence kgsl/syncpoint_fence_expire kgsl/syncpoint_timestamp kgsl/syncpoint_timestamp_expire \
  kgsl/adreno_preempt_trigger kgsl/adreno_preempt_done kgsl/kgsl_context_create; do
  [ -e $T/events/$e/enable ] && echo 1 > $T/events/$e/enable
done
echo 1 > $T/tracing_on
sh /data/local/tmp/open_close.sh 1780 1340 $N
echo 0 > $T/tracing_on; cat $T/trace > /data/local/tmp/kf.txt; rmdir $T
