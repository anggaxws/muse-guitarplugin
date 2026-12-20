#import <AudioToolbox/AudioToolbox.h>
typedef struct Processor Processor;
#ifdef __cplusplus
extern "C" {
#endif
Processor * _Nonnull createProcessor(void);
void destroyProcessor(Processor * _Nonnull);
void prepare(Processor * _Nonnull,double,int,int);
void beginBuzzCapture(Processor * _Nonnull);
int readBuzzMask(Processor * _Nonnull);
void publish(Processor * _Nonnull,const float * _Nonnull,int,int);
float referenceLevel(const float * _Nonnull,int);
float detectorPeak(Processor * _Nonnull);
void muteOutput(Processor * _Nonnull,int);
float meter(Processor * _Nonnull,int);
AUInternalRenderBlock _Nonnull renderer(Processor * _Nonnull);
#ifdef __cplusplus
}
#endif
