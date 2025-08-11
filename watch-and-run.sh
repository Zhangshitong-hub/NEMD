#!/bin/bash

# 使用一个数组记录哪些任务已经执行过
# Use an array to track which tasks have been executed
declare -A executed

# 初始化为未执行状态
# Initialize all to "not executed" status
for i in $(seq 0 99); do
    executed[$i]=0
done

echo "start monitoring the generation of md1.gro to md99.gro "

while true; do
    for i in $(seq 0 99); do
        file="md${i}.gro"
        if [[ -f $file && ${executed[$i]} -eq 0 ]]; then
            echo "$file detected. Running ./model_treat-onlyNIT.sh $i"
            ./model_treat-onlyNIT.sh "$i"
            executed[$i]=1
        fi
    done

    # 检查是否所有都已执行完毕，是则退出
    # Check if all files have been processed, exit if done
    all_done=true
    for i in $(seq 0 99); do
        if [[ ${executed[$i]} -eq 0 ]]; then
            all_done=false
            break
        fi
    done

    if $all_done; then
        echo "All mdX.gro files have been detected and processed, exiting monitoring."
        break
    fi

    sleep 60  # 每 120 秒检测一次，可根据需要调整
done
