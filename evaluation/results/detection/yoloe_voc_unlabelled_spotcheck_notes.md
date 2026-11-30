# Visual spot-check of YOLOE detections in categories VOC does not label

Evidence type: manual verification by visual inspection of crops (not ground truth).
Model: listenvision_yoloe_320.tflite SHA256 2b39cc22ac1591ab19a23576171eb62ffa9ad5dbdaa22dcfe4b63a4a98b557eb (commit 877153c).
Detections at or above the app threshold (0.30) on VOC 2007 test: 129 in total. Sheets: yoloe_voc_unlabelled_category_spotcheck_0..2.jpg (tile numbers = n in the JSON).

| Category | Detections | Clearly correct | Clearly wrong | Too small/dark to judge |
|---|---|---|---|---|
| door | 29 | about 21 | about 8 (windows, shutters, a cabinet, blurred edges) | 0 |
| stairs | 5 | 2 (one staircase, one escalator) | 3 (a bench, a bed frame, stacked timber) | 0 |
| wall | 8 | 8 | 0 | 0 |
| pole | 1 | 0 (a palm trunk) | 1 | 0 |
| trash bin | 86 | about 23 | about 27 (post boxes, computer towers, a stove, speakers, plant pots, a pet carrier, a sign) | about 36 |

Counts are approximate judgements by one person and should be re-checked by the author before citing.
