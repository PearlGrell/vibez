import { BadGatewayException, Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';

/**
 * Profile photos in a private Oracle bucket, one per user.
 * PHOTOS_BUCKET_URL is a pre-authenticated request for the bucket (object reads and writes), ending in /o/.
 */
@Injectable()
export class PhotosService {
  private readonly logger = new Logger(PhotosService.name);

  private url(userId: string) {
    const base = process.env.PHOTOS_BUCKET_URL;
    if (!base) throw new ServiceUnavailableException('Photo uploads are not set up yet.');
    return `${base.replace(/\/*$/, '/')}profiles/${encodeURIComponent(userId)}`;
  }

  async save(userId: string, photo: Buffer, type: string) {
    const res = await fetch(this.url(userId), {
      method: 'PUT',
      headers: { 'content-type': type },
      body: new Uint8Array(photo),
      signal: AbortSignal.timeout(20_000),
    }).catch(() => null);
    if (!res?.ok) {
      this.logger.error(`Bucket refused a photo: ${res?.status ?? 'no answer'}`);
      throw new BadGatewayException('Could not save the photo. Try again.');
    }
  }

  async get(userId: string): Promise<Buffer | null> {
    const res = await fetch(this.url(userId), { signal: AbortSignal.timeout(20_000) }).catch(() => null);
    if (res?.status === 404) return null;
    if (!res?.ok) throw new BadGatewayException('Could not load the photo.');
    const photo = Buffer.from(await res.arrayBuffer());
    return photo.length ? photo : null;
  }

  /** The bucket link can't delete, so a deleted account's photo is overwritten with an empty file. */
  async clear(userId: string) {
    if (!process.env.PHOTOS_BUCKET_URL) return;
    if (await this.get(userId)) await this.save(userId, Buffer.alloc(0), 'application/octet-stream');
  }
}
