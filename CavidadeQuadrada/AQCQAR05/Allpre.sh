#!/bin/bash

meshes=("malhacqvAR05-4.5.msh")

base_dir=$(pwd)

for mesh in "${meshes[@]}"; do
    case_name="${mesh}"   # mantém extensão .msh
    case_dir="${base_dir}/case_${case_name}"

    echo "Preparando $mesh..."

    rm -rf "$case_dir"
    mkdir -p "$case_dir"

    # Copia pastas base
    cp -r "${base_dir}/0.orig" "${base_dir}/system" "${base_dir}/constant" "$case_dir"/
    cp "${base_dir}/$mesh" "$case_dir"/

    pushd "$case_dir" > /dev/null

    # Converte a malha
    gmshToFoam "$mesh"

    # Ajusta boundary
    boundary_file="constant/polyMesh/boundary"
    if [ -f "$boundary_file" ]; then
        sed -i '/frontandback/,/type/s/type.*/type empty;/' "$boundary_file"
        for patch in leftWall rightWall bottomWall topWall squareObstacle; do
            sed -i "/$patch/,/type/s/type.*/type wall;/" "$boundary_file"
        done
    else
        echo "Erro: arquivo boundary não encontrado!"
        popd > /dev/null
        exit 1
    fi

    # Roda checkMesh só informativo
    checkMesh > checkMesh.log

    popd > /dev/null
    echo "Preparação de $case_name concluída."
done

