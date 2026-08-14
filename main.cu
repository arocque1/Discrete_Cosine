#include <stdio.h>
#include <stdlib.h>
#include "kernel.cu"
#include "support.h"
// Include the images for testing
#include "beach_640x480.h"
#include "desert_1920x1280.h"
#include "desert_2400x1600.h"
#include "desert_640x427.h"
#include "image1.h"
#include "sky_640x426.h"
#include "sky_1280x853.h"
#include "sky_1920x1280.h"
//#include "sky_5184x3456.h"
#include "test_256x256.h"
#include "test_128x128.h"
#include "test_32x32.h"
#include "test_64x64.h"

int main (int argc, char *argv[])
{

    Timer timer;
    cudaError_t cuda_ret;

    // Initialize host variables ----------------------------------------------
    
    string filename = argv[1];
    string kernel_type = argv[2];

    if(kernel_type == "simple"){
        printf("#######################Simple Kernel#######################\n\n");
    }
    else if(kernel_type == "shared"){
        printf("#######################Shared Kernel#######################\n\n");
    }
    else if(kernel_type == "coarse_a"){
        printf("#######################Coarsening Kernel (A)#######################\n\n");
        printf("Coarsening: %d\n", COARSEN);
    }
    else if(kernel_type == "coarse_b"){
        printf("#######################Coarsening Kernel (B)#######################\n\n");
        printf("Coarsening: %d\n", COARSEN);
    }

    printf("Block size: %dx%d\n", BLOCK_SIZE, BLOCK_SIZE);
    printf("Computing for %s...\n", filename.c_str());
    printf("\nSetting up the problem..."); fflush(stdout);
    startTime(&timer);

    float *f_h, *F_h;
    float *f_d, *F_d;
    size_t f_sz, F_sz;
    //printf("filename:[%s]\n", filename.c_str());
    const int* image;
    int width;
    int height;
    
    if (filename == "beach_640x480") {
        image  = &beach_640x480[0][0];
        width  = BEACH_640X480_WIDTH;
        height = BEACH_640X480_HEIGHT;
    }
    else if (filename == "desert_1920x1280") {
        image  = &desert_1920x1280[0][0];
        width  = DESERT_1920X1280_WIDTH;
        height = DESERT_1920X1280_HEIGHT;
    }
    else if (filename == "desert_2400x1600") {
        image  = &desert_2400x1600[0][0];
        width  = DESERT_2400X1600_WIDTH;
        height = DESERT_2400X1600_HEIGHT;
    }
    else if (filename == "desert_640x427") {
        image  = &desert_640x427[0][0];
        width  = DESERT_640X427_WIDTH;
        height = DESERT_640X427_HEIGHT;
    }
    else if (filename == "image1") {
        image  = &image1[0][0];
        width  = IMAGE1_WIDTH;
        height = IMAGE1_HEIGHT;
    }
    else if (filename == "sky_640x426") {
        image  = &sky_640x426[0][0];
        width  = SKY_640X426_WIDTH;
        height = SKY_640X426_HEIGHT;
    }
    else if (filename == "sky_1280x853") {
        image  = &sky_1280x853[0][0];
        width  = SKY_1280X853_WIDTH;
        height = SKY_1280X853_HEIGHT;
    }
    else if (filename == "sky_1920x1280") {
        image  = &sky_1920x1280[0][0];
        width  = SKY_1920X1280_WIDTH;
        height = SKY_1920X1280_HEIGHT;
    }
    /*
    else if (filename == "sky_5184x3456") {
        image  = &sky_5184x3456[0][0];
        width  = SKY_5184X3456_WIDTH;
        height = SKY_5184X3456_HEIGHT;
    }
        */
    else if (filename == "test_256x256") {
        image  = &test_256x256[0][0];
        width  = TEST_256X256_WIDTH;
        height = TEST_256X256_HEIGHT;
    }
    else if (filename == "test_128x128") {
        image  = &test_128x128[0][0];
        width  = TEST_128X128_WIDTH;
        height = TEST_128X128_HEIGHT;
    }
    else if (filename == "test_32x32") {
        image  = &test_32x32[0][0];
        width  = TEST_32X32_WIDTH;
        height = TEST_32X32_HEIGHT;
    }
    else if (filename == "test_64x64") {
        image  = &test_64x64[0][0];
        width  = TEST_64X64_WIDTH;
        height = TEST_64X64_HEIGHT;
    }
    else {
        printf("Unknown image name: %s\n", filename.c_str());
        exit(1);
    }
    

    f_sz = height*width;
    F_sz = f_sz;

    f_h = (float*) malloc( sizeof(float)*f_sz);

    for(int row = 0; row < height; row++){
        for(int col = 0; col < width; col++){
            f_h[row*width + col] = image[row*width + col];
        }
    }
    F_h = (float*) malloc( sizeof(float)*F_sz);

    stopTime(&timer); printf("%f s\n", elapsedTime(timer));
    // Allocate device variables ----------------------------------------------

    printf("Allocating device variables..."); fflush(stdout);
    startTime(&timer);
    
    cuda_ret = cudaMalloc((void **) &f_d, sizeof(float)*f_sz);
	if(cuda_ret != cudaSuccess) FATAL("Unable to allocate device memory");

    cuda_ret = cudaMalloc((void **) &F_d, sizeof(float)*F_sz);
	if(cuda_ret != cudaSuccess) FATAL("Unable to allocate device memory");

    cudaDeviceSynchronize();
    stopTime(&timer); printf("%f s\n", elapsedTime(timer));

    // Copy host variables to device ------------------------------------------

    printf("Copying data from host to device..."); fflush(stdout);
    startTime(&timer);

    cuda_ret = cudaMemcpy(f_d, f_h, sizeof(float)*f_sz, cudaMemcpyHostToDevice);
	if(cuda_ret != cudaSuccess) FATAL("Unable to copy memory to device");

    cudaDeviceSynchronize();
    stopTime(&timer); printf("%f s\n", elapsedTime(timer));

    // Launch kernel using standard sgemm interface ---------------------------

    unsigned int GRID_SIZE_ROW = ceil(double(height)/double(BLOCK_SIZE));
    unsigned int GRID_SIZE_COL = ceil(double(width)/double(BLOCK_SIZE));

    if(kernel_type == "simple"){
        dim3 blockDim(BLOCK_SIZE, BLOCK_SIZE, 1);
        dim3 gridDim(GRID_SIZE_COL, GRID_SIZE_ROW, 1);
        printf("Launching simple kernel..."); fflush(stdout);
        dct<<<gridDim, blockDim>>>(f_d, F_d, height, width);
    }

    else if(kernel_type == "shared"){
        dim3 blockDim(BLOCK_SIZE, BLOCK_SIZE, 1);
        dim3 gridDim(GRID_SIZE_COL, GRID_SIZE_ROW, 1);
        printf("Launching shared kernel..."); fflush(stdout);
        dct_shared<<<gridDim, blockDim>>>(f_d, F_d, height, width);
    }
    else if (kernel_type == "coarse_a"){
        GRID_SIZE_ROW = ceil(double(GRID_SIZE_ROW)/double(COARSEN));
        GRID_SIZE_COL = ceil(double(GRID_SIZE_COL)/double(COARSEN));
        dim3 blockDim(BLOCK_SIZE, BLOCK_SIZE, 1);
        dim3 gridDim(GRID_SIZE_COL, GRID_SIZE_ROW, 1);
        printf("Launching coarsening kernel..."); fflush(stdout);
        dct_coarse_a<<<gridDim, blockDim>>>(f_d, F_d, height, width);
    }
    else if(kernel_type == "coarse_b"){
        GRID_SIZE_ROW = ceil(double(GRID_SIZE_ROW)/double(COARSEN));
        GRID_SIZE_COL = ceil(double(GRID_SIZE_COL)/double(COARSEN));
        dim3 blockDim(BLOCK_SIZE, BLOCK_SIZE, 1);
        dim3 gridDim(GRID_SIZE_COL, GRID_SIZE_ROW, 1);
        printf("Launching coarsening kernel..."); fflush(stdout);
        dct_coarse_b<<<gridDim, blockDim>>>(f_d, F_d, height, width);
    }
        

    startTime(&timer);

    cuda_ret = cudaDeviceSynchronize();
	if(cuda_ret != cudaSuccess) FATAL("Unable to launch kernel");

    stopTime(&timer); printf("%f s\n", elapsedTime(timer));

    // Copy device variables from host ----------------------------------------

    printf("Copying data from device to host..."); fflush(stdout);
    startTime(&timer);

    cuda_ret = cudaMemcpy(F_h, F_d, sizeof(float)*F_sz, cudaMemcpyDeviceToHost);
	if(cuda_ret != cudaSuccess) FATAL("Unable to copy memory from device");

    cudaDeviceSynchronize();
    stopTime(&timer); printf("%f s\n", elapsedTime(timer));

    // Verify correctness -----------------------------------------------------

    printf("Verifying results..."); fflush(stdout);

    verify(f_h, F_h, height, width, filename);


    // Free memory ------------------------------------------------------------

    free(f_h);
    free(F_h);
    
    cudaFree(f_d);
    cudaFree(F_d);


    return 0;

}
