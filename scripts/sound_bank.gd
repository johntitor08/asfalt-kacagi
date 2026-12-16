class_name SoundBank
extends Resource
## Önceden üretilmiş sesler (yalnızca web sürümü). Masaüstünde bütün sesler açılışta kodla üretilir;
## tarayıcıda tek iş parçacığı olduğundan aynı kodun çıktısı `--ses-bankasi` ile dosyaya yazılıp pakete konur.

@export var sfx := {}      # ad -> Array[AudioStreamWAV]
@export var ambient := {}  # sehir / cirtlak / yagmur -> AudioStreamWAV
@export var music := {}    # parça adı -> AudioStreamWAV
@export var engine := {}   # motor / siren -> AudioStreamWAV
