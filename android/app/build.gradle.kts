import java.util.Base64

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 실행 값(--dart-define, --dart-define-from-file)을 읽는다. Flutter가 "키=값"을
// base64로 바꿔 쉼표로 이어 `dart-defines` 속성에 넘긴다
val dartDefines: Map<String, String> = (project.findProperty("dart-defines") as String?)
    ?.split(",")
    ?.mapNotNull { runCatching { String(Base64.getDecoder().decode(it)) }.getOrNull() }
    ?.mapNotNull { entry -> entry.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] } }
    ?.toMap() ?: emptyMap()

android {
    namespace = "kr.westone.gaegulbook"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "kr.westone.gaegulbook"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 카카오 로그인 리다이렉트 스킴(kakao{네이티브 앱 키}). 키는 config/dev.json
        // (gitignore)에만 두고 저장소에 넣지 않는다. 없으면 로그인만 실패한다
        manifestPlaceholders["kakaoNativeAppKey"] = dartDefines["KAKAO_NATIVE_APP_KEY"] ?: "unset"
    }

    buildTypes {
        release {
            // 12b 테스트 빌드: 이 PC 디버그 키로 서명한다(Google 로그인 SHA-1과
            // 카카오 키 해시가 이 키로 등록돼 있다). 출시 키는 15단계에서 만든다
            signingConfig = signingConfigs.getByName("debug")
            // 코드 축소(R8)에서 지키는 규칙(카카오 SDK 플러그인)
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

flutter {
    source = "../.."
}
