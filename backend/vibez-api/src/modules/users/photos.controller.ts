import {
  BadRequestException,
  Controller,
  Get,
  NotFoundException,
  Param,
  PayloadTooLargeException,
  Post,
  Req,
  Res,
  UseGuards,
} from '@nestjs/common';
import type { Request, Response } from 'express';
import { CurrentUser, type UserPayload } from 'src/common/decorators/current-user.decorator';
import { AuthGuard } from '../auth/guards/auth.guard';
import { PhotosService } from './photos.service';

const MAX_BYTES = 5 * 1024 * 1024;

function imageType(b: Buffer): string | null {
  if (b.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return 'image/jpeg';
  if (b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (b.toString('latin1', 0, 4) === 'RIFF' && b.toString('latin1', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

@Controller('photos')
export class PhotosController {
  constructor(private readonly photosService: PhotosService) {}

  /** The request body is the image itself. */
  @Post()
  @UseGuards(AuthGuard)
  async upload(@CurrentUser() user: UserPayload, @Req() req: Request) {
    const chunks: Buffer[] = [];
    let size = 0;
    for await (const chunk of req) {
      size += chunk.length;
      if (size > MAX_BYTES) throw new PayloadTooLargeException('Photos can be up to 5 MB.');
      chunks.push(chunk);
    }
    const photo = Buffer.concat(chunks);
    const type = imageType(photo);
    if (!type) throw new BadRequestException('Use a JPEG, PNG or WebP photo.');
    await this.photosService.save(user.sub, photo, type);
    // The time makes apps load the new photo instead of a cached one.
    return { url: `${req.protocol}://${req.get('host')}/api/photos/${user.sub}?v=${Date.now()}` };
  }

  @Get(':userId')
  async show(@Param('userId') userId: string, @Res() res: Response) {
    const photo = /^[\w~-]+$/.test(userId) ? await this.photosService.get(userId) : null;
    const type = photo && imageType(photo);
    if (!type) throw new NotFoundException('Photo not found.');
    res.set({ 'Content-Type': type, 'Cache-Control': 'public, max-age=604800' }).send(photo);
  }
}
