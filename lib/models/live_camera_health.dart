enum LiveCameraHealth {
  starting,
  waitingForFrame,
  active,
  lowLight,
  interrupted,
  unavailable,
  paused;

  bool get hasCurrentView => this == active || this == lowLight;

  String get title => switch (this) {
    starting => 'Starting guidance',
    waitingForFrame => 'Waiting for camera frames',
    active => 'Guidance active',
    lowLight => 'Low light',
    interrupted => 'Guidance interrupted',
    unavailable => 'Camera unavailable',
    paused => 'Guidance paused',
  };

  String get cameraStatus => switch (this) {
    starting => 'Rear camera starting',
    waitingForFrame => 'Rear camera open, waiting for a current frame',
    active => 'Rear camera live',
    lowLight => 'Rear camera live. Detection may be unreliable.',
    interrupted => 'Rear camera is not responding',
    unavailable => 'Check camera access, then stop and try again.',
    paused => 'Camera guidance paused in the background',
  };
}
