#include <iostream>
#include <fstream>
#include <string>
#include <math.h>
#include "beach_640x480.h"
#include "desert_1920x1280.h"
#include "desert_2400x1600.h"
#include "desert_640x427.h"
#include "image1.h"
#include "sky_640x426.h"
#include "sky_1280x853.h"
#include "sky_1920x1280.h"
#include "sky_5184x3456.h"
#include "test_256x256.h"
#include "test_128x128.h"
#include "test_32x32.h"
#include "test_64x64.h"

#include "utilities.h"

#define WRITE
#define N 8

int main(int argc, char* argv[]){

    string filename;
    if (argc == 2) {
        filename = argv[1];
    } else {
        printf("\n    Invalid input parameters!"
           "\n    Usage: ./sgemm                # All matrices are 1000 x 1000"
           "\n    Usage: ./sgemm <m>            # All matrices are m x m"
           "\n    Usage: ./sgemm <m> <k> <n>    # A: m x k, B: k x n, C: m x n"
           "\n");
        exit(0);
    }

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
    else if (filename == "sky_5184x3456") {
        image  = &sky_5184x3456[0][0];
        width  = SKY_5184X3456_WIDTH;
        height = SKY_5184X3456_HEIGHT;
    }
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

    float Cu;
    float Cv;
    float sum;
    int blocksX = width / N;
    int blocksY = height / N;
    int imgX;
    int imgY;
    float pixel_val;

    start(); // allocate memory

    //float* f = (float*)malloc(N*N*sizeof(float));
    float* F = (float*)malloc(width*height*sizeof(float));

    float malloc_time = stop();

    start(); // runtime
    for (int by = 0; by < blocksY; by++) {
        for (int bx = 0; bx < blocksX; bx++) {

            // DCT
            for (int u = 0; u < N; u++) {

                if(u == 0){
                    Cu = sqrt(1.0/N);
                }
                else{
                    Cu = sqrt(2.0/N);
                }

                for (int v = 0; v < N; v++) {
                    
                    if(v == 0){
                        Cv = sqrt(1.0/N);
                    }
                    else{
                        Cv = sqrt(2.0/N);
                    }

                    sum = 0.0;
                    for (int x = 0; x < N; x++) {
                        for (int y = 0; y < N; y++) {
                            imgY = by * N + y;
                            imgX = bx * N + x;
                            pixel_val = image[imgY * width + imgX] - 128.0;
                            sum += pixel_val * cos((PI * (x + 0.5) * u) / N) * cos((PI * (y + 0.5) * v) / N);
                        }
                    }
                    F[(by * N + v) * width + (bx * N + u)] = Cu * Cv * sum;
                }
            }
        }
    }

    float runtime = stop();

    /*
    for(int row = 0; row < N; row++){
        for(int col = 0; col < N; col++){
            printf("F[%d][%d] = %f\n", row, col, F[row*IMG_WIDTH+col]);
        }
    }
    */

    #ifdef WRITE
    
    write_dct_h(F, height, width, filename);

    #endif

    start(); // free memory

    //free(f);
    free(F);

    float free_mem_time = stop();

    printf("Allocating device variables...%f s\n", malloc_time/1000.0);
    printf("Launching algorithm...%f s\n", runtime/1000.0);
    printf("Freeing memory...%f s\n", free_mem_time/1000.0);



    return 0;
}