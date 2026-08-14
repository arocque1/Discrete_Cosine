
#include <stdio.h>
#include <math.h>

const int N = 8;
const int BLOCK_SIZE = N;
const int COARSEN = 2;
const int TILE_SZ = N * COARSEN;

__global__ void dct(const float *f, float* F, int height, int width) {

    /********************************************************************
     *
     *   f: Raw image
     *   F: DCT of the raw image
     *   height: height of the image
     *   width: width of the image
     *
     ********************************************************************/

    const float PI = 3.14159265;
    
    int block_start_y = blockIdx.y*blockDim.y;
    int block_start_x = blockIdx.x*blockDim.x;

    int row = block_start_y + threadIdx.y;
    int col = block_start_x + threadIdx.x;

    int u = threadIdx.x;
    int v = threadIdx.y;
    float Cu;
    float Cv;
    float pixel_val;

    if(row < height && col < width){
        if(u == 0){
            Cu = sqrt(1.0/N);
        }
        else{
            Cu = sqrt(2.0/N);
        }
            
        if(v == 0){
            Cv = sqrt(1.0/N);
        }
        else{
            Cv = sqrt(2.0/N);
        }

        float sum = 0.0;
        for (int y = 0; y < N; y++) {
            for (int x = 0; x < N; x++) {
                pixel_val = f[(block_start_y+y)*width + block_start_x+x] - 128.0;
                sum += pixel_val * cos((PI * (x + 0.5) * u) / N) * cos((PI * (y + 0.5) * v) / N);
            }
        }
        F[row * width + col] = Cu * Cv * sum;
    }

}

__global__ void dct_shared(const float *f, float* F, int height, int width) {

    /********************************************************************
     *
     *   f: Raw image
     *   F: DCT of the raw image
     *   height: height of the image
     *   width: width of the image
     *
     ********************************************************************/

    const float PI = 3.14159265;

    __shared__ float f_s[BLOCK_SIZE][BLOCK_SIZE];
    
    int block_start_y = blockIdx.y*blockDim.y;
    int block_start_x = blockIdx.x*blockDim.x;

    int row = block_start_y + threadIdx.y;
    int col = block_start_x + threadIdx.x;

    int idx_x = threadIdx.x;
    int idx_y = threadIdx.y;
    int u = threadIdx.x % N;
    int v = threadIdx.y % N;

    int tile_idx_x = threadIdx.x / N;
    int tile_idx_y = threadIdx.y / N;

    float Cu;
    float Cv;
    float pixel_val;

    if(row < height && col < width){
        f_s[idx_y][idx_x] = f[row*width + col]; 
    }

    __syncthreads();

    if(row < height && col < width){

        if(u == 0){
            Cu = sqrt(1.0/N);
        }
        else{
            Cu = sqrt(2.0/N);
        }
            
        if(v == 0){
            Cv = sqrt(1.0/N);
        }
        else{
            Cv = sqrt(2.0/N);
        }

        float sum = 0.0;
        for (int y = 0; y < N; y++) {
            for (int x = 0; x < N; x++) {
                pixel_val = f_s[tile_idx_y*N + y][tile_idx_x*N + x] - 128.0;
                sum += pixel_val * cos((PI * (x + 0.5) * u) / N) * cos((PI * (y + 0.5) * v) / N);
            }
        }
        F[row * width + col] = Cu * Cv * sum;
    }
}

__global__ void dct_coarse_a(const float *f, float* F, int height, int width) {

    /********************************************************************
     *
     *   f: Raw image
     *   F: DCT of the raw image
     *   height: height of the image
     *   width: width of the image
     *
     *   Assumes block size always = N = 8
     *
     ********************************************************************/

    const float PI = 3.14159265;

    int tx = threadIdx.x;
    int ty = threadIdx.y;

    int u = tx;
    int v = ty;
    
    int block_start_y = blockIdx.y*blockDim.y*COARSEN;
    int block_start_x = blockIdx.x*blockDim.x*COARSEN;

    int row;
    int col;

    float Cu;
    float Cv;
    float pixel_val;
    float sum;

    __shared__ float f_s[N][N];

    for(int cy = 0; cy < COARSEN; cy++){
        for(int cx = 0; cx < COARSEN; cx++){
            row = block_start_y + cy * N + ty;
            col = block_start_x + cx * N + tx;
            if(row < height && col < width){
                f_s[ty][tx] = f[row*width + col]; 
            }
            
            __syncthreads();

            if(row < height && col < width){
                if(u == 0){
                    Cu = sqrt(1.0/N);
                }
                else{
                    Cu = sqrt(2.0/N);
                }
                    
                if(v == 0){
                    Cv = sqrt(1.0/N);
                }
                else{
                    Cv = sqrt(2.0/N);
                }

                sum = 0.0;
                for (int y = 0; y < N; y++) {
                    for (int x = 0; x < N; x++) {
                        pixel_val = f_s[y][x] - 128.0;
                        sum += pixel_val * cos((PI * (x + 0.5) * u) / N) * cos((PI * (y + 0.5) * v) / N);
                    }
                }
                F[row * width + col] = Cu * Cv * sum;
            }
            __syncthreads();
        }
    }
}

__global__ void dct_coarse_b(const float *f, float* F, int height, int width) {

    /********************************************************************
     *
     *   f: Raw image
     *   F: DCT of the raw image
     *   height: height of the image
     *   width: width of the image
     *
     *   Assumes block size always = N = 8
     *
     ********************************************************************/

    const float PI = 3.14159265;

    int tx = threadIdx.x;
    int ty = threadIdx.y;

    int u = tx;
    int v = ty;

    int row;
    int col;
    int load_row;
    int load_col;

    float Cu;
    float Cv;
    float sum;
    float pixel_val;

    int block_start_y = blockIdx.y * blockDim.y * COARSEN;
    int block_start_x = blockIdx.x * blockDim.x * COARSEN;

    __shared__ float f_s[TILE_SZ][TILE_SZ];

    for (int cy = 0; cy < COARSEN; cy++) {
        for (int cx = 0; cx < COARSEN; cx++) {
            load_row = block_start_y + cy * N + ty;
            load_col = block_start_x + cx * N + tx;
            if (load_row < height && load_col < width) {
                f_s[cy * N + ty][cx * N + tx] = f[load_row * width + load_col];
            }
        }
    }
    __syncthreads();

    
    for (int cy = 0; cy < COARSEN; cy++) {
        for (int cx = 0; cx < COARSEN; cx++) {
            row = block_start_y + cy * N + ty;
            col = block_start_x + cx * N + tx;

            if (row < height && col < width) {
                if(u == 0){
                    Cu = sqrt(1.0/N);
                }
                else{
                    Cu = sqrt(2.0/N);
                }
                    
                if(v == 0){
                    Cv = sqrt(1.0/N);
                }
                else{
                    Cv = sqrt(2.0/N);
                }

                sum = 0;
                for (int y = 0; y < N; y++) {
                    for (int x = 0; x < N; x++) {
                        pixel_val = f_s[cy*N + y][cx*N + x] - 128.0;
                        sum += pixel_val * cos((PI * (x + 0.5) * u) / N) * cos((PI * (y + 0.5) * v) / N);
                    }
                }
                F[row * width + col] = Cu * Cv * sum;
            }
        }
    }
}