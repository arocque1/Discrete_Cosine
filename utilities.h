#ifndef UTILITIES_H
#define UTILITIES_H

#include <chrono>
#include <algorithm>
#include <cctype>
using namespace std;
const float PI = 3.14159265;

chrono::high_resolution_clock::time_point t_start;

void start() {
    t_start = chrono::high_resolution_clock::now();
}

double stop() {
    auto t_end = chrono::high_resolution_clock::now();
    double elapsedMs = chrono::duration<double, milli>(t_end - t_start).count();
    return elapsedMs;
}

void write_dct_h(float* F, int height, int width, string image_name) {
    string upperName = image_name;
    transform(upperName.begin(), upperName.end(), upperName.begin(), ::toupper);

    string filename   = image_name + "_dct.h";
    string guard       = upperName + "_DCT_DATA_H";
    string widthVar     = upperName + "_DCT_WIDTH";
    string heightVar     = upperName + "_DCT_HEIGHT";
    string arrayName      = image_name + "_dct";

    ofstream outFile(filename);

    outFile << "// Auto-generated DCT coefficients from " << image_name << ".bmp\n";
    outFile << "// DCT coefficient matrix\n";
    outFile << "#ifndef " << guard << "\n#define " << guard << "\n\n";
    outFile << "const int " << widthVar  << " = " << width  << ";\n";
    outFile << "const int " << heightVar << " = " << height << ";\n\n";
    outFile << "static const float " << arrayName << "[" << heightVar << "][" << widthVar << "] = {\n";

    for (int row = 0; row < height; row++) {
        outFile << "  {";
        for (int col = 0; col < width; col++) {
            outFile << F[row * width + col];
            if (col < width - 1) outFile << ",";
        }
        outFile << "},\n";
    }

    outFile << "};\n\n#endif\n";
    outFile.close();
}

#endif
