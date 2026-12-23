# Dataset used for the offline detection evaluation

ListenVision's offline detection results (CP2 report, Section 4.5, Table 4.6 and Figure 4.2) were measured on the **PASCAL VOC 2007 test set**: 4,952 labelled photographs.

## Why the images are not in this repository

PASCAL VOC is a public benchmark created by other researchers, and its photographs come from Flickr and remain under Flickr's terms of use. They are therefore not redistributed here. Anyone can download the same set from the source below.

## Source

- Download: [VOCtest_06-Nov-2007.zip](https://github.com/ultralytics/assets/releases/download/v0.0.0/VOCtest_06-Nov-2007.zip) (mirror of the official PASCAL VOC 2007 test set)
- Official site: [host.robots.ox.ac.uk/pascal/VOC/voc2007](http://host.robots.ox.ac.uk/pascal/VOC/voc2007/)
- Citation: Everingham, M., Van Gool, L., Williams, C. K. I., Winn, J., & Zisserman, A. (2010). The PASCAL Visual Object Classes (VOC) challenge. *International Journal of Computer Vision, 88*(2), 303–338. https://doi.org/10.1007/s11263-009-0275-4

The image count and a SHA-256 fingerprint of the annotations are recorded in [`../results/detection/dataset_and_model_manifest.json`](../results/detection/dataset_and_model_manifest.json), so a downloaded copy can be checked against the one used here.

## Which labels are used

VOC labels five of ListenVision's ten target categories: person, chair, dining table (mapped to "table"), bicycle, and car, bus and motorbike (mapped to "vehicle"). Objects marked "difficult" in the annotations are ignored. Stairs, doors, poles, bins and walls have no VOC labels, so they cannot be scored with this dataset.

## How to reproduce the results

1. Install Python 3 with `numpy`, `pillow` and `ai-edge-litert`.
2. Download and unzip the file above. The folder that contains `Annotations/`, `JPEGImages/` and `ImageSets/` is the dataset root (normally `VOCdevkit/VOC2007`).
3. Copy the two models from `assets/models/` (`yolo_model.tflite` and `listenvision_yoloe_320.tflite`) into the folder you run the scripts from.
4. Run the detectors (the last argument is the low score cut-off kept for the precision–recall curves; each build's own operating threshold is applied afterwards):

```
python evaluation/detection/detect_eval.py coco  voc2007test VOCdevkit/VOC2007 raw 0.10
python evaluation/detection/detect_eval.py yoloe voc2007test VOCdevkit/VOC2007 raw 0.10
```

5. Compute the metrics. `detect_metrics.py` expects raw files for both datasets (VOC 2007 test and COCO128), so run step 4 for COCO128 as well, or use the raw files already saved in [`../results/detection/raw/`](../results/detection/raw/):

```
python evaluation/detection/detect_metrics.py evaluation/results/detection/raw results_check
```

The saved outputs in [`../results/detection/`](../results/detection/) are the ones reported in the CP2 report.

## Other data in this repository

The remaining evaluation data was produced by this project and is included in full:

- simulated distance and priority inputs and outputs: [`../results/simulated/`](../results/simulated/)
- phone session logs, battery and temperature records and screenshots: [`../device/runs/`](../device/runs/)
- automated test results: [`../results/automated/`](../results/automated/)
