#include <avif/avif.h>

// 8-bit RGBA in, AVIF out. Release `*out` with zx_avif_free.
int zx_avif_encode(const uint8_t *rgba, uint32_t width, uint32_t height, int quality, int speed, uint8_t **out, size_t *out_len) {
    avifImage *image = avifImageCreate(width, height, 8, AVIF_PIXEL_FORMAT_YUV420);
    if (!image) return AVIF_RESULT_OUT_OF_MEMORY;
    image->colorPrimaries = AVIF_COLOR_PRIMARIES_BT709;
    image->transferCharacteristics = AVIF_TRANSFER_CHARACTERISTICS_SRGB;
    image->matrixCoefficients = AVIF_MATRIX_COEFFICIENTS_BT601;
    image->yuvRange = AVIF_RANGE_FULL;

    avifRGBImage rgb;
    avifRGBImageSetDefaults(&rgb, image);
    rgb.format = AVIF_RGB_FORMAT_RGBA;
    rgb.pixels = (uint8_t *)rgba;
    rgb.rowBytes = width * 4;
    avifResult result = avifImageRGBToYUV(image, &rgb);

    avifEncoder *encoder = result == AVIF_RESULT_OK ? avifEncoderCreate() : NULL;
    if (encoder) {
        encoder->codecChoice = AVIF_CODEC_CHOICE_AOM;
        encoder->maxThreads = 1;
        encoder->quality = quality;
        encoder->qualityAlpha = AVIF_QUALITY_LOSSLESS;
        encoder->speed = speed;
        avifRWData data = AVIF_DATA_EMPTY;
        result = avifEncoderWrite(encoder, image, &data);
        *out = data.data;
        *out_len = data.size;
        avifEncoderDestroy(encoder);
    } else if (result == AVIF_RESULT_OK) {
        result = AVIF_RESULT_OUT_OF_MEMORY;
    }
    avifImageDestroy(image);
    return result;
}

void zx_avif_free(uint8_t *data, size_t len) {
    avifRWData raw = { data, len };
    avifRWDataFree(&raw);
}
