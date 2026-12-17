# Допоміжні функції для скриптів лабораторних. source lib.sh
# X <ns> cmd... : виконує команду у просторі імен з "промптом"
X(){ local ns=$1 lb; lb=$(echo ${1} | sed "s/.*\(pc[12]\|rt\)$/\1/" | tr a-z A-Z); shift; echo "[$lb]\$ $*"; ip netns exec $ns "$@" 2>&1; }
# XS <ns> "shell string": те саме, але для рядка з пайпами/редіректами
XS(){ local ns=$1 lb; lb=$(echo ${1} | sed "s/.*\(pc[12]\|rt\)$/\1/" | tr a-z A-Z); shift; echo "[$lb]\$ $*"; ip netns exec $ns bash -c "$*" 2>&1; }
# shot <name> <title> : початок запису виводу в shots/<name>.txt (і на екран); використання: shot n t < <(...)  або shot_run
SH=${SH:-shots}; mkdir -p $SH
shot(){ local n=$1 t=$2; { echo "#title: $t"; cat; } | tee $SH/$n.txt; }
