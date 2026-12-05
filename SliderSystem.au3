#cs ----------------------------------------------------------------------------
 AutoIt Version: 3.3.16.1
 UDF Name: GUI-Slider-MultiMonitor
 Description: Multi-Monitor GUI Slider System UDF
 Author: Ralle1976
 Version: 2.1.0
 License: MIT

 Include path of the UDF. The implementation lives in
 src\modules\SliderSystem.au3 and is shared with the demo application, so
 there is exactly one copy of the public API.

 Functions:
   _SliderSystem_Init($hGUI)
   _SliderSystem_SetMode($sMode)
   _SliderSystem_GetMode()
   _SliderSystem_EnableAutoSlideIn($bEnable, $iDelay)
   _SliderSystem_EnableVisualizer($bEnable)
   _SliderSystem_SlideLeft(), _SliderSystem_SlideRight(), _SliderSystem_SlideUp(), _SliderSystem_SlideDown()
   _SliderSystem_SlideIn()
   _SliderSystem_ShowConfig()
   _SliderSystem_GetCurrentMonitor(), _SliderSystem_IsSlideOut(), _SliderSystem_GetSlidePosition()
   _SliderSystem_UpdateVisualizer()
   _SliderSystem_RefreshMonitors()
   _SliderSystem_Cleanup()
#ce ----------------------------------------------------------------------------

#include-once

#include "src\modules\SliderSystem.au3"
