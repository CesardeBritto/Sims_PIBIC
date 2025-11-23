#!/bin/bash

meshes=("malhacqvAR06-5.1.msh" "malhacqvAR06-5.2.msh" "malhacqvAR06-5.3.msh" "malhacqvAR06-5.4.msh" "malhacqvAR06-5.5.msh")

base_dir=$(pwd)

for mesh in "${meshes[@]}"; do
    case_name="${mesh%.msh}"
    case_dir="${base_dir}/case_${case_name}"

    echo "Preparando $mesh..."

    rm -rf "$case_dir"
    mkdir -p "$case_dir"

    cp -r "${base_dir}/0.orig" "${base_dir}/system" "${base_dir}/constant" "$case_dir"/
    cp "${base_dir}/$mesh" "$case_dir"/

    pushd "$case_dir" > /dev/null

    gmshToFoam "$mesh"

    boundary_file="constant/polyMesh/boundary"
    if [ -f "$boundary_file" ]; then
        sed -i '/frontandback/,/type/s/type.*/type empty;/' "$boundary_file"
        for patch in leftWall rightWall bottomWall topWall squareObstacle;  do
            sed -i "/$patch/,/type/s/type.*/type wall;/" "$boundary_file"
        done
    else
        echo "Erro: arquivo boundary não encontrado!"
        popd > /dev/null
        exit 1
    fi

    popd > /dev/null
    echo "Preparação de $case_name concluída."
done
