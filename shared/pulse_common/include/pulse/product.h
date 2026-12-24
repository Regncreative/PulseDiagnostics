/* Product name and version of Pulse Diagnostics, in one place for the C++
 * code (constants.hpp, version.hpp) and for the version resources of
 * PulseService.exe (PulseService.rc) and Pulse.exe (Runner.rc), which can only
 * read preprocessor definitions. Plain C on purpose: the resource compiler
 * reads .h files for their #defines only. */
#ifndef PULSE_PRODUCT_H_
#define PULSE_PRODUCT_H_

#define PULSE_PRODUCT_NAME "Pulse Diagnostics"
#define PULSE_SERVICE_DISPLAY_NAME "Pulse Diagnostics Service"

#define PULSE_VERSION_MAJOR 1
#define PULSE_VERSION_MINOR 7
#define PULSE_VERSION_PATCH 0
#define PULSE_VERSION_STRING "1.7.0"

#endif /* PULSE_PRODUCT_H_ */
