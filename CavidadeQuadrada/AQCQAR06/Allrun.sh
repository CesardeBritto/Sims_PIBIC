#!/bin/bash
set -e

# ---------------- CONFIG ----------------
# Valores de viscosidade
nu_values=(0.263915 0.0834572 0.0263915 0.00834572 0.00263915 0.000834572 0.000263915)

# Nome(s) da malha-base
meshes=("malhacqvAR06-5.5.msh")

# Diretório base
base_dir=$(pwd)

# Parâmetros para pós-processamento
TIME=1500          # diretório de tempo a ler
FIELD=gradT        # campo a ler
DOMAIN_L=5.0       # altura total L do domínio

# ------------- Função: parse_patch_gradT -------------
parse_patch_gradT () {
    local field_file="$1"
    local patch="$2"
    if [ ! -f "$field_file" ]; then
        echo "N/A N/A"
        return
    fi

    python3 - "$field_file" "$patch" "$DOMAIN_L" <<'PY'
import re, sys
field_file, patch, L = sys.argv[1], sys.argv[2], float(sys.argv[3])
try:
    s = open(field_file, 'r', encoding='utf-8', errors='ignore').read()
except FileNotFoundError:
    print("N/A N/A")
    sys.exit(0)

pat = rf"{patch}\s*\{{.*?value\s+nonuniform\s+List<vector>\s*(\d+)\s*\((.*?)\)\s*;.*?\}}"
m = re.search(pat, s, re.S)
if m:
    vec_block = m.group(2)
    tuples = re.findall(r"\(([^)]+)\)", vec_block)
    xs = []
    for t in tuples:
        parts = t.replace(",", " ").split()
        if parts:
            try: xs.append(float(parts[0]))
            except: pass
    N = len(xs)
    if N == 0:
        print("N/A N/A"); sys.exit(0)
    idx = max(range(N), key=lambda i: abs(xs[i]))
    max_x = xs[idx]
    dy = L / N
    y_pos = (idx + 1) * dy - dy / 2.0
    print(f"{max_x} {y_pos}")
    sys.exit(0)

mu = re.search(rf"{patch}\s*\{{.*?value\s+uniform\s*\(([^)]+)\)\s*;.*?\}}", s, re.S)
if mu:
    parts = mu.group(1).replace(",", " ").split()
    try:
        x = float(parts[0])
        print(f"{x} {L/2.0}")
        sys.exit(0)
    except: pass

print("N/A N/A")
PY
}

# ---------------- LOOP PRINCIPAL ----------------
for mesh_name in "${meshes[@]}"; do
    base_case="${base_dir}/case_${mesh_name}"

    for nu in "${nu_values[@]}"; do
        case_name="${mesh_name}_nu${nu}"
        case_dir="${base_dir}/case_${case_name}"
        output_file="${base_dir}/data_${case_name}.txt"

        echo
        echo "========== Rodando caso: ${case_name} =========="

        # Copia o caso-base
        rm -rf "$case_dir"
        cp -r "$base_case" "$case_dir"

        pushd "$case_dir" > /dev/null

        # Atualiza viscosidade no transportProperties
        sed -i -E "s/([[:space:]]*nu[[:space:]]+)[0-9.eE+-]+/\1${nu}/" constant/transportProperties

        # Restaura a pasta 0
        rm -rf 0
        cp -r 0.orig 0

        # Executa a simulação
        start_time=$(date +%s)
        buoyantBoussinesqPimpleFoam > "log.${case_name}" 2>&1
        end_time=$(date +%s)
        run_time=$((end_time - start_time))

        # Verifica número de células
        checkMesh > checkMesh.log 2>&1 || true
        num_cells=$(grep -m1 "cells:" checkMesh.log | awk '{print $2}')

        # Lê médias das paredes
        left_file_avg="postProcessing/surfaceFieldValue_leftWall_avg/0/surfaceFieldValue.dat"
        right_file_avg="postProcessing/surfaceFieldValue_rightWall_avg/0/surfaceFieldValue.dat"

        if [ -f "$left_file_avg" ]; then
            value_mean_left=$(tail -n 1 "$left_file_avg" | awk '{print $NF}')
        else
            value_mean_left="N/A"
        fi

        if [ -f "$right_file_avg" ]; then
            value_mean_right=$(tail -n 1 "$right_file_avg" | awk '{print $NF}')
        else
            value_mean_right="N/A"
        fi

        # Gradiente máximo e posição
        gradT_file="${case_dir}/${TIME}/${FIELD}"
        read max_left  ypos_left  <<< "$(parse_patch_gradT "$gradT_file" leftWall)"
        read max_right ypos_right <<< "$(parse_patch_gradT "$gradT_file" rightWall)"

        # Salva resultados
        {
            echo "Case: $case_name"
            echo "Viscosidade (nu): $nu"
            echo "LeftWall - MeanNormalGradT: $value_mean_left"
            echo "RightWall - MeanNormalGradT: $value_mean_right"
            echo "LeftWall - MaxGradT_x: $max_left"
            echo "LeftWall - Ypos: $ypos_left"
            echo "RightWall - MaxGradT_x: $max_right"
            echo "RightWall - Ypos: $ypos_right"
            echo "Number of volumes: $num_cells"
            echo "Total runtime (s): $run_time"
        } > "$output_file"

        popd > /dev/null
        echo "✅ Finalizado ${case_name}"
    done
done

echo
echo "🎯 Todas as simulações foram concluídas!"

