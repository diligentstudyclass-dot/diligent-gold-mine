import os
import re
from PIL import Image, ImageDraw

for gradle_file in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
    if os.path.exists(gradle_file):
        with open(gradle_file, "r") as f:
            content = f.read()
        if gradle_file.endswith(".kts"):
            content = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 21", content)
            content = content.replace(
                "compileOptions {",
                "compileOptions {\n        isCoreLibraryDesugaringEnabled = true"
            )
            if "dependencies {" in content:
                content = content.replace(
                    "dependencies {",
                    'dependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")'
                )
            else:
                content += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")\n}\n'
        else:
            content = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 21", content)
            content = content.replace(
                "compileOptions {",
                "compileOptions {\n        coreLibraryDesugaringEnabled true"
            )
            if "dependencies {" in content:
                content = content.replace(
                    "dependencies {",
                    'dependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"'
                )
            else:
                content += '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"\n}\n'
        with open(gradle_file, "w") as f:
            f.write(content)

sizes = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192
}

for folder, size in sizes.items():
    img = Image.new("RGBA", (size, size), (14, 8, 23, 255))
    draw = ImageDraw.Draw(img)
    pad = int(size * 0.1)
    draw.rounded_rectangle(
        [pad, pad, size - pad, size - pad],
        radius=int(size * 0.22),
        fill=(26, 18, 40, 255),
        outline=(245, 158, 11, 255),
        width=max(2, size // 28)
    )
    cx, cy = size // 2, size // 2
    w, h = int(size * 0.30), int(size * 0.26)
    diamond = [
        (cx - int(w * 0.6), cy - h),
        (cx + int(w * 0.6), cy - h),
        (cx + w, cy - int(h * 0.25)),
        (cx, cy + h),
        (cx - w, cy - int(h * 0.25))
    ]
    draw.polygon(diamond, fill=(245, 158, 11, 255))
    inner = [
        (cx - int(w * 0.3), cy - int(h * 0.7)),
        (cx + int(w * 0.3), cy - int(h * 0.7)),
        (cx + int(w * 0.5), cy - int(h * 0.25)),
        (cx, cy + int(h * 0.55)),
        (cx - int(w * 0.5), cy - int(h * 0.25))
    ]
    draw.polygon(inner, fill=(253, 224, 71, 255))
    out_dir = f"android/app/src/main/res/{folder}"
    os.makedirs(out_dir, exist_ok=True)
    img.save(f"{out_dir}/ic_launcher.png")
print("Android setup and icon generation complete.")
