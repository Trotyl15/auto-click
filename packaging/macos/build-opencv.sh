#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUILD="$ROOT/.build"
VERSION=4.12.0
PREFIX="$BUILD/opencv"
export PATH="/opt/homebrew/bin:$PATH"

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
  echo "Run this build on an Apple Silicon Mac." >&2
  exit 1
fi
command -v cmake >/dev/null || { echo "Install CMake on the build machine." >&2; exit 1; }
mkdir -p "$BUILD"
if [[ ! -d "$BUILD/opencv-$VERSION" ]]; then
  curl -fL --retry 3 "https://github.com/opencv/opencv/archive/refs/tags/$VERSION.tar.gz" \
    -o "$BUILD/opencv-$VERSION.tar.gz"
  tar -xzf "$BUILD/opencv-$VERSION.tar.gz" -C "$BUILD"
fi

cmake -S "$BUILD/opencv-$VERSION" -B "$BUILD/opencv-build" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
  -DBUILD_SHARED_LIBS=OFF -DOPENCV_GENERATE_PKGCONFIG=ON \
  -DBUILD_LIST=core,imgproc,imgcodecs,calib3d,dnn,features2d,highgui,objdetect,photo,video,videoio \
  -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF \
  -DBUILD_JAVA=OFF -DBUILD_opencv_python3=OFF \
  -DWITH_FFMPEG=OFF -DWITH_GSTREAMER=OFF -DWITH_AVFOUNDATION=OFF \
  -DWITH_OPENCL=OFF -DWITH_IPP=OFF -DWITH_ITT=OFF -DWITH_LAPACK=OFF \
  -DWITH_EIGEN=OFF -DWITH_TBB=OFF -DWITH_VTK=OFF \
  -DWITH_TIFF=OFF -DWITH_WEBP=OFF -DWITH_OPENEXR=OFF \
  -DWITH_OPENJPEG=OFF -DWITH_JASPER=OFF -DWITH_QUIRC=OFF \
  -DBUILD_ZLIB=ON -DBUILD_JPEG=ON -DBUILD_PNG=ON -DBUILD_PROTOBUF=ON
cmake --build "$BUILD/opencv-build" --parallel "${BUILD_JOBS:-6}"
cmake --install "$BUILD/opencv-build"
