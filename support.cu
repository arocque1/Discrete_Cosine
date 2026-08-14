#include <fstream>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>

#include "support.h"
// Include the dct images to verify
#include "beach_640x480_dct.h"
#include "desert_1920x1280_dct.h"
#include "desert_2400x1600_dct.h"
#include "desert_640x427_dct.h"
#include "image1_dct.h"
#include "sky_640x426_dct.h"
#include "sky_1280x853_dct.h"
#include "sky_1920x1280_dct.h"
//#include "sky_5184x3456_dct.h"
#include "test_256x256_dct.h"
#include "test_128x128_dct.h"
#include "test_32x32_dct.h"
#include "test_64x64_dct.h"

void verify(float *f, float *F, int height, int width, string filename) {

  const float* image_dct_ref;
  if (filename == "beach_640x480") {
        image_dct_ref  = &beach_640x480_dct[0][0];
    }
    else if (filename == "desert_1920x1280") {
        image_dct_ref  = &desert_1920x1280_dct[0][0];
    }
    else if (filename == "desert_2400x1600") {
        image_dct_ref  = &desert_2400x1600_dct[0][0];
    }
    else if (filename == "desert_640x427") {
        image_dct_ref  = &desert_640x427_dct[0][0];
    }
    else if (filename == "image1") {
        image_dct_ref  = &image1_dct[0][0];
    }
    else if (filename == "sky_640x426") {
        image_dct_ref  = &sky_640x426_dct[0][0];
    }
    else if (filename == "sky_1280x853") {
        image_dct_ref  = &sky_1280x853_dct[0][0];
    }
    else if (filename == "sky_1920x1280") {
        image_dct_ref  = &sky_1920x1280_dct[0][0];
    }
    /*
    else if (filename == "sky_5184x3456") {
        image  = &sky_5184x3456_dct[0][0];
        width  = SKY_5184X3456_DCT_WIDTH;
        height = SKY_5184X3456_DCT_HEIGHT;
    }
        */
    else if (filename == "test_256x256") {
        image_dct_ref  = &test_256x256_dct[0][0];
    }
    else if (filename == "test_128x128") {
        image_dct_ref  = &test_128x128_dct[0][0];
    }
    else if (filename == "test_32x32") {
        image_dct_ref  = &test_32x32_dct[0][0];
    }
    else if (filename == "test_64x64") {
        image_dct_ref  = &test_64x64_dct[0][0];
    }
    else {
        printf("Unknown image name: %s\n", filename.c_str());
        exit(1);
    }

  const float tolerance = 1e-3;

  for(int row = 0; row < height; ++row) {
    for(int col = 0; col < width; ++col) {
      float error = image_dct_ref[row*width + col] - F[row*width + col];
      if (abs(error) > tolerance) {
        printf("[%d, %d]: Serial: %f  |  GPU: %f\n", row, col, image_dct_ref[row*width + col], F[row*width + col]);
        printf("Error: %f\n", error);
        printf("TEST FAILED\n\n");
        exit(0);
      }
    }
  }
  printf("TEST PASSED\n\n");

}

void startTime(Timer* timer) {
    gettimeofday(&(timer->startTime), NULL);
}

void stopTime(Timer* timer) {
    gettimeofday(&(timer->endTime), NULL);
}

float elapsedTime(Timer timer) {
    return ((float) ((timer.endTime.tv_sec - timer.startTime.tv_sec) \
                + (timer.endTime.tv_usec - timer.startTime.tv_usec)/1.0e6));
}

