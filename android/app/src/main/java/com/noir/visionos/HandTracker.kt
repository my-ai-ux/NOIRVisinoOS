package com.noir.visionos

import android.content.Context
import android.graphics.Bitmap
import android.graphics.PointF
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import kotlin.math.hypot

class HandTracker(
    context: Context,
    private val onHandUpdate: (PointF?, Boolean, Boolean) -> Unit
) {
    private var handLandmarker: HandLandmarker? = null
    private var wasPinching = false

    init {
        try {
            val baseOptions = BaseOptions.builder()
                .setModelAssetPath("hand_landmarker.task")
                .build()
            val options = HandLandmarker.HandLandmarkerOptions.builder()
                .setBaseOptions(baseOptions)
                .setNumHands(1)
                .setRunningMode(RunningMode.IMAGE)
                .build()
            handLandmarker = HandLandmarker.createFromOptions(context, options)
        } catch (_: Exception) {}
    }

    fun processBitmap(bitmap: Bitmap) {
        val landmarker = handLandmarker ?: return
        try {
            val mpImage = BitmapImageBuilder(bitmap).build()
            val result = landmarker.detect(mpImage)
            val landmarks = result.landmarks().firstOrNull()
            if (landmarks == null || landmarks.size < 9) {
                wasPinching = false
                onHandUpdate(null, false, false)
                return
            }

            val thumbTip = landmarks[4]
            val indexTip = landmarks[8]
            val dist = hypot((indexTip.x() - thumbTip.x()).toDouble(), (indexTip.y() - thumbTip.y()).toDouble())
            val isPinching = dist < 0.055
            val justClicked = isPinching && !wasPinching
            wasPinching = isPinching

            onHandUpdate(PointF(indexTip.x(), indexTip.y()), isPinching, justClicked)
        } catch (_: Exception) {}
    }
}
