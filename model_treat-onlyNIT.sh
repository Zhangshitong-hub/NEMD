#!/bin/bash

# GROMACS PDB转换脚本（支持灵活文件名）
# 功能：通过变量控制文件名数字部分，将.gro文件转换为.pdb文件
# 用法：./model_treat-onlyNIT.sh [文件编号]

# GROMACS PDB Conversion Script (Supports Flexible Filenames)
# Function: Controls file numbering via variables, converts .gro files to .pdb files
# Usage: ./model_treat-onlyNIT.sh [File Number]

# 设置默认文件编号
# Set default file number
file_num="0"  # 默认使用0（生成md0.gro -> md0.pdb）# Default uses 0 (generates md0.gro -> md0.pdb)


n_common_1=60  # 增加的数量（例如 NIT 增加 60）# Number of additional residues to add (e.g., NIT increase by 60)
n_common_2=0  # 增加的数量（例如 MET 增加 0）# Number of additional residues to add (e.g., MET increase by 0)




# 定义要删除的Z坐标区间
# Define Z-coordinate exclusion ranges
exclude_z1_min=5
exclude_z1_max=195
exclude_z2_min=250
exclude_z2_max=450

# 如果提供了参数，则使用参数作为文件编号
# If an argument is provided, use it as the file number
if [ $# -ge 1 ]; then
    # 检查参数是否为纯数字
    # Check if the argument is a pure number
    if [[ $1 =~ ^[0-9]+$ ]]; then
        file_num="$1"
    else
        echo "Error: Argument must be a number"
        echo "Usage: $0 [File Number]"
        exit 1
    fi
fi

# 构建文件名
# Construct filenames
input_gro="md${file_num}.gro"
output_pdb="md${file_num}.pdb"



# 检查输入文件是否存在
# Check if the input file exists
if [ ! -f "$input_gro" ]; then
    echo "error：input file $input_gro doesnot exist"
    exit 1
fi

# 执行转换命令
# Execute the conversion command
echo "CONVERTING $input_gro TO $output_pdb ..."
editconf -f "$input_gro" -o "$output_pdb"

# 检查结果
# Check the result
if [ $? -ne 0 ]; then
    echo "error：failed"
    exit 1
elif [ ! -f "$output_pdb" ]; then
    echo "error：the outfile $output_pdb failed to be generated。"
    exit 1
else
    echo "DONE!"
    echo "The output file: $output_pdb"
    
    # 快速验证输出文件
    if grep -q "ATOM" "$output_pdb"; then
        atom_count=$(grep -c "ATOM" "$output_pdb")
        echo "The file contains $atom_count atoms"
    else
        echo "warning：the output does not contain ATOM"
    fi
fi


# 输入和输出文件
# Input and output files
input_file="md${file_num}.pdb"
intermediate_file="md$((file_num + 1))_input_m.pdb"
modified_file="md$((file_num + 1))_input.pdb"
topol_file="topol.top"
updated_topol_file="topol-$((file_num + 1)).top"


target_residues="NIT|MET"

# 检查输入文件是否存在
# Check if the input file exists
if [[ ! -f "$input_file" ]]; then
    echo "Error: Input file $input_file does not exist."
    exit 1
fi

# **第一遍扫描**：标记需要删除的 NIT 和 MET 残基编号
# **First Pass**: Identify NIT and MET residues to delete based on Z-coordinates
declare -A exclude_residues  # 用于存储要删除的残基编号  # Stores residue numbers to delete

awk -v z1_min=$exclude_z1_min -v z1_max=$exclude_z1_max -v z2_min=$exclude_z2_min -v z2_max=$exclude_z2_max -v target="$target_residues" '
{
    if ($1 == "ATOM" || $1 == "HETATM") {
        residue_name = substr($0, 18, 3);  # 提取残基名称 (18-20列)  # Extract residue name (columns 18-20)
        resid_str = substr($0, 23, 4);     # 提取残基编号 (23-26列)  # Extract residue number (columns 23-26)
        gsub(" ", "", resid_str);          # 去掉空格，确保正确读取残基编号  # Remove spaces to ensure correct residue number
        resid = resid_str + 0;             # 转换为数字  # Convert to numeric
        z_coord = substr($0, 47, 8) + 0;   # 读取 Z 坐标 # Read Z-coordinate

        # Only process NIT and MET residues
        # 只处理 NIT 和 MET 残基
        if (residue_name ~ target) {
            if ((z_coord > z1_min && z_coord < z1_max) || (z_coord > z2_min && z_coord < z2_max)) {
                exclude_residues[resid] = 1;
            }
        }
    }
}
END {
    for (res in exclude_residues) {
        print res;
    }
}
' "$input_file" > exclude_residues.txt

# **第二遍扫描**：删除被标记的 NIT 和 MET 残基
# **Second Pass**: Delete the marked NIT and MET residues
awk '
BEGIN {
    while ((getline line < "exclude_residues.txt") > 0) {
        exclude_residues[line] = 1;
    }
    close("exclude_residues.txt");
}
{
    if ($1 == "ATOM" || $1 == "HETATM") {
        residue_name = substr($0, 18, 3);  # 提取残基名称  # Extract residue name
        resid_str = substr($0, 23, 4);     # 提取残基编号  # Extract residue number
        gsub(" ", "", resid_str);
        resid = resid_str + 0;

        # 只删除 NIT 和 MET 的原子   # Only delete NIT and MET residues
        if ((residue_name == "NIT" || residue_name == "MET") && (resid in exclude_residues)) {
            next;  # 该残基需要删除，跳过这行  # Skip this line (delete the residue)
        }
    }
    print $0;
}
' "$input_file" > "$intermediate_file"

# 清理临时文件 # Clean up temporary files
rm -f exclude_residues.txt

# 确保输出文件生成 # Verify the output file was generated
if [[ -f "$intermediate_file" ]]; then
    echo "Filtered PDB file saved as $intermediate_file."
else
    echo "Error: Failed to create $intermediate_file."
    exit 1
fi



###############################################
# 2. 修改过滤后的文件：将 NIT.txt 和 MET.txt 内容插入到指定位置，
#    最终生成的文件保存为 $modified_file
#
#    - 将 NIT.txt 中的所有内容插入到文件的第4行之后；
#    - 将 MET.txt 中的所有内容插入到倒数第二行之前（即在总行数减 2 的位置之后）。
###############################################

###############################################
# 2. Modify the filtered file: Insert NIT.txt and MET.txt content at specific positions,
#    and save the final file as $modified_file
#
#    - Insert all content from NIT.txt after line 4;
#    - Insert all content from MET.txt before the second-to-last line.
###############################################

# 检查 NIT.txt 和 MET.txt 是否存在
# Check if NIT.txt and MET.txt exist

if [[ ! -f "NIT.txt" ]]; then
    echo "Error: NIT.txt does not exist."
    exit 1
fi
if [[ ! -f "MET.txt" ]]; then
    echo "Error: MET.txt does not exist."
    exit 1
fi

# 第一步：在第4行之后插入 NIT.txt
# Step 1: Insert NIT.txt after line 4
sed '4r NIT.txt' "$intermediate_file" > temp1.pdb

# 第二步：确定插入 MET.txt 的位置（倒数第2行之前）
# Step 2: Insert MET.txt before the second-to-last line
total_lines=$(wc -l < temp1.pdb)
insertion_line=$(( total_lines - 2 ))  # 将 MET.txt 插入到倒数第2行之前 # Insert MET.txt before the second-to-last line
sed "${insertion_line}r MET.txt" temp1.pdb > "$modified_file"

rm temp1.pdb

echo "Modified PDB file with NIT.txt and MET.txt inserted saved as $modified_file."

###############################################
# 3. 统计 md1_input_m.pdb 文件中定义的残基种类和数量
###############################################
###############################################
# 3. Count residue types and quantities defined in md1_input_m.pdb
###############################################

declare -A residue_count
residue_count["NIT"]=0
residue_count["MOF"]=1
residue_count["GRA"]=1
residue_count["MET"]=0

# 统计每种残基在 md1_input_m.pdb 中的数量
# Count residues in md1_input_m.pdb
awk '
function trim(s) {
    gsub(/^[ \t]+/, "", s);
    gsub(/[ \t]+$/, "", s);
    return s;
}
{
    if ($1 == "ATOM" || $1 == "HETATM") {
        res = trim(substr($0, 18, 3));  # 提取残基名称字段（18-20列） # Extract residue name (columns 18-20)
        res_id = substr($0, 23, 4);  # 提取残基编号（23-26列） # Extract residue number (columns 23-26)
        gsub(" ", "", res_id);  # 去掉空格，确保正确读取残基编号 # Remove spaces for correct residue number

        if (res == "NIT") {
            seen_nit[res_id]++;  # 记录 NIT 残基编号  # Track NIT residue numbers
        } else if (res == "MET") {
            seen_met[res_id]++;  # 记录 MET 残基编号 # Track MET residue numbers
        }
    }
}
END {
    print "NIT", length(seen_nit);  # 直接使用去重的残基编号数量  # Output unique residue counts
    print "MET", length(seen_met);
}
' "$intermediate_file" > temp_raw.txt

# 将统计的结果加载到数组中
# Load counts into the array
while read res count; do
    residue_count[$res]=$count
done < temp_raw.txt

# 增加 NIT 和 MET 的数量
# Increment NIT and MET counts
residue_count["NIT"]=$((residue_count["NIT"] + n_common_1))
residue_count["MET"]=$((residue_count["MET"] + n_common_2))

# 输出到 temp.txt，确保顺序为 NIT, MOF, GRA, MET # Save to temp.txt in order: NIT, MOF, GRA, MET
> temp.txt  # 清空 temp.txt 文件 # Clear temp.txt
for res in "NIT" "MOF" "GRA" "MET"; do
    echo "$res ${residue_count[$res]}" >> temp.txt
done

echo "Residue counts updated and saved in temp.txt."

###############################################
# 4. 用 temp.txt 替换 topol.top 中 [ molecules ] 后的内容，生成 topol1.top
###############################################

###############################################
# 4. Replace content after [ molecules ] in topol.top with temp.txt, generating topol1.top
###############################################


if [[ ! -f "temp.txt" ]]; then
    echo "Error: temp.txt does not exist. Cannot update topology file."
    exit 1
fi

awk -v temp="temp.txt" '
    /^[[:space:]]*\[[[:space:]]*molecules[[:space:]]*\][[:space:]]*$/ {
        print $0
        while ((getline line < temp) > 0) {
            print line
        }
        close(temp)
        skip = 1
        next
    }
    !skip { print }
' "$topol_file" > "$updated_topol_file"

if [[ -f "$updated_topol_file" ]]; then
    echo "Updated topology file saved as $updated_topol_file."
else
    echo "Error: Failed to create $updated_topol_file."
    exit 1
fi


grompp -f md.mdp -p topol-$((file_num + 1)).top -c md$((file_num + 1))_input.pdb  -o md$((file_num + 1)).tpr -r md$((file_num + 1))_input.pdb -maxwarn 2
echo "md$((file_num + 1)).tpr has been generated"

qsub gromacs.md$((file_num + 1)).pbs
echo "md$((file_num + 1)).pbs has been submitted"

rm -rf \#*
