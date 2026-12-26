#import <Foundation/Foundation.h>
#include <OpenCL/opencl.h>
#include <stdio.h>

int main(void) {
    cl_uint numPlatforms = 0;
    cl_int err = clGetPlatformIDs(0, NULL, &numPlatforms);
    printf("clGetPlatformIDs err=%d numPlatforms=%u\n", err, numPlatforms);
    if (err != CL_SUCCESS || numPlatforms == 0) return 1;
    cl_platform_id plats[16];
    clGetPlatformIDs(16, plats, &numPlatforms);
    int foundNvidia = 0;
    for (cl_uint i = 0; i < numPlatforms; i++) {
        char pbuf[256] = {0};
        clGetPlatformInfo(plats[i], CL_PLATFORM_NAME, 255, pbuf, NULL);
        printf("Platform[%u]: %s\n", i, pbuf);
        cl_uint ndev = 0;
        cl_int de = clGetDeviceIDs(plats[i], CL_DEVICE_TYPE_ALL, 0, NULL, &ndev);
        printf("  clGetDeviceIDs(ALL) err=%d count=%u\n", de, ndev);
        if (de == CL_SUCCESS && ndev > 0) {
            cl_device_id devs[32];
            clGetDeviceIDs(plats[i], CL_DEVICE_TYPE_ALL, 32, devs, &ndev);
            for (cl_uint j = 0; j < ndev; j++) {
                char dname[256] = {0}, dven[256] = {0};
                clGetDeviceInfo(devs[j], CL_DEVICE_NAME, 255, dname, NULL);
                clGetDeviceInfo(devs[j], CL_DEVICE_VENDOR, 255, dven, NULL);
                cl_uint maxCUs = 0; clGetDeviceInfo(devs[j], CL_DEVICE_MAX_COMPUTE_UNITS, sizeof(maxCUs), &maxCUs, NULL);
                printf("  Device[%u]: name='%s' vendor='%s' compute_units=%u\n", j, dname, dven, maxCUs);
                if (strstr(dven, "NVIDIA") || strstr(dname, "40HX") || strstr(dname, "NVIDIA")) foundNvidia++;
            }
        }
    }
    printf("OpenCL result: NVIDIA 40HX OpenCL devices = %d -> %s\n", foundNvidia, foundNvidia ? "AVAILABLE" : "NOT IMPLEMENTED (no NVIDIA OpenCL backend)");
    return foundNvidia ? 0 : 2;
}
