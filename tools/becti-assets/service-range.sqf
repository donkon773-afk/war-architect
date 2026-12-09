/* Native BECTI service-range rule (CTI_UI_Service_RangeStill): the source is
   within range and both the source and the serviced vehicle are below 5 m. */
params ["_distance","_range","_sourceHeight","_vehicleHeight"];
_distance<=_range && {_sourceHeight<5} && {_vehicleHeight<5}
