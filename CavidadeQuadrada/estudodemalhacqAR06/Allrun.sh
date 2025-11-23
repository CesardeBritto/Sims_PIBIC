#!/bin/bash

# ---------------- Config ----------------
meshes=("malhacqvAR06-5.1" "malhacqvAR06-5.2" "malhacqvAR06-5.3" "malhacqvAR06-5.4" "malhacqvAR06-5.5")
base_dir=$(pwd)
TIME=1500          # diretório de tempo a ler (ex.: 1500)
FIELD=gradT        # arquivo do campo a ler (ex.: gradT)
DOMAIN_L=5.0       # altura total L do domínio para o cálculo de y

# ------------- Função: parse_patch_gradT -------------
# Lê $TIME/$FIELD, pega a lista de vetores no boundary 'patch',
# retorna: "maxGradTx   y_pos" (ou "N/A N/A" se não achar)
parse_patch_gradT () {
    local field_file="$1"   # caminho tipo: case_xxx/1500/gradT
    local patch="$2"        # ex.: leftWall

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

# Tenta: value nonuniform List<vector> N ( ... );
pat = rf"{patch}\s*\{{.*?value\s+nonuniform\s+List<vector>\s*(\d+)\s*\((.*?)\)\s*;.*?\}}"
m = re.search(pat, s, re.S)
if m:
    vec_block = m.group(2)
    # extrai todos os "(x y z)"
    tuples = re.findall(r"\(([^)]+)\)", vec_block)
    xs = []
    for t in tuples:
        parts = t.replace(",", " ").split()
        if parts:
            try:
                xs.append(float(parts[0]))  # componente x
            except ValueError:
                pass

    N = len(xs)
    if N == 0:
        print("N/A N/A")
        sys.exit(0)

    # índice do maior |x|
    idx = max(range(N), key=lambda i: abs(xs[i]))
    max_x = xs[idx]

    # passo e posição em y (0..L): y = (idx+1)*dy - dy/2, dy = L/N
    dy = L / N
    y_pos = (idx + 1) * dy - dy / 2.0

    print(f"{max_x} {y_pos}")
    sys.exit(0)

# Fallback: value uniform (x y z);
mu = re.search(rf"{patch}\s*\{{.*?value\s+uniform\s*\(([^)]+)\)\s*;.*?\}}", s, re.S)
if mu:
    parts = mu.group(1).replace(",", " ").split()
    try:
        x = float(parts[0])
        # N = 1 -> centro em L/2
        print(f"{x} {L/2.0}")
        sys.exit(0)
    except Exception:
        pass

print("N/A N/A")
PY
}

# ---------------- Loop dos casos ----------------
for case_name in "${meshes[@]}"; do
    case_dir="${base_dir}/case_${case_name}"
    output_file="${base_dir}/data_${case_name}.txt"

    echo "Executando $case_name..."
    pushd "$case_dir" > /dev/null

    # Verifica células (apenas informativo)
    checkMesh > checkMesh.log 2>&1 || true
    num_cells=$(grep -m1 "cells:" checkMesh.log | awk '{print $2}')

    # Restaura a pasta 0 a partir de 0.orig
    rm -rf 0
    cp -r 0.orig 0

    # Roda o solver e mede o tempo
    start_time=$(date +%s)
    buoyantBoussinesqPimpleFoam > "log.${case_name}" 2>&1
    end_time=$(date +%s)
    run_time=$((end_time - start_time))

    # Médias (mantém leitura via surfaceFieldValue)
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

    # Agora: máximo e posição a partir de 1500/gradT (boundaryField)
    gradT_file="${case_dir}/${TIME}/${FIELD}"

    read max_left  ypos_left  <<< "$(parse_patch_gradT "$gradT_file" leftWall)"
    read max_right ypos_right <<< "$(parse_patch_gradT "$gradT_file" rightWall)"

    # Salva resultados no arquivo de saída
    {
        echo "Mesh: $case_name"
        echo "LeftWall - MeanNormalGradT: $value_mean_left"
        echo "RightWall - MeanNormalGradT: $value_mean_right"
        echo "LeftWall - MaxGradT_x: $max_left"
        echo "LeftWall - Ypos: $ypos_left"
        echo "RightWall - MaxGradT_x: $max_right"
        echo "RightWall - Ypos: $ypos_right"
        echo "Number of volumes: $num_cells"
        echo "Total runtime (seconds): $run_time"
    } > "$output_file"

    popd > /dev/null
    echo "Finalizado $case_name"
done

echo "Todas as simulações foram concluídas!"

