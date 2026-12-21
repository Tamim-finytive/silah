import { Injectable, BadRequestException, ForbiddenException, NotFoundException, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { promises as fs } from 'fs';
import * as path from 'path';
import { v4 as uuidv4 } from 'uuid';
import { PrismaService } from '../../common/prisma/prisma.service';

export interface FileUploadPayload {
  originalname: string;
  buffer: Buffer;
  mimetype: string;
  size: number;
}

@Injectable()
export class UploadsService {
  private readonly logger = new Logger(UploadsService.name);

  constructor(private readonly config: ConfigService, private readonly prisma: PrismaService) {}

  private getUploadsRoot(): string {
    const configured =
      this.config.get<string>('UPLOADS_DIR') || process.env.UPLOADS_DIR;
    return configured
      ? path.resolve(configured)
      : path.resolve(process.cwd(), 'uploads');
  }

  private sanitizeSegment(value: string, label: string): string {
    const clean = value?.trim();
    if (!clean || !/^[a-zA-Z0-9._-]+$/.test(clean) || clean.includes('..')) {
      throw new BadRequestException(`Invalid ${label}`);
    }
    return clean;
  }

  async getLocalFilePath(folder: string, filename: string): Promise<string> {
    const safeFolder = this.sanitizeSegment(folder, 'folder');
    const safeFilename = this.sanitizeSegment(filename, 'filename');
    const uploadsRoot = this.getUploadsRoot();
    const fullPath = path.resolve(uploadsRoot, safeFolder, safeFilename);

    if (!fullPath.startsWith(`${uploadsRoot}${path.sep}`)) {
      throw new BadRequestException('Invalid file path');
    }

    try {
      await fs.access(fullPath);
    } catch {
      throw new NotFoundException('File not found');
    }

    return fullPath;
  }

  async uploadFile(
    file: FileUploadPayload,
    folder = 'announcements',
    baseUrl?: string,
  ): Promise<{ url: string; size: number; mimeType: string }> {
    if (!file || !file.buffer) {
      throw new BadRequestException('No file provided');
    }

    const safeFolder = this.sanitizeSegment(folder, 'folder');

    // Determine extension
    const originalExt = file.originalname?.split('.').pop() || 'bin';
    const cleanExt = originalExt.replace(/[^a-zA-Z0-9]/g, '').toLowerCase() || 'bin';
    const fileName = `${Date.now()}_${uuidv4().substring(0, 8)}.${cleanExt}`;
    const uploadsRoot = this.getUploadsRoot();
    const folderPath = path.join(uploadsRoot, safeFolder);
    const fullPath = path.join(folderPath, fileName);

    try {
      await fs.mkdir(folderPath, { recursive: true });
      await fs.writeFile(fullPath, file.buffer);

      const configuredBase =
        this.config.get<string>('PUBLIC_BASE_URL') || process.env.PUBLIC_BASE_URL;
      const apiPrefix =
        (this.config.get<string>('API_PREFIX') || process.env.API_PREFIX || 'v1')
          .replace(/^\/+|\/+$/g, '');
      const resolvedBase = (configuredBase || baseUrl || '').replace(/\/+$/, '');
      const relativeUrl = `/${apiPrefix}/uploads/files/${safeFolder}/${fileName}`;
      const publicUrl = resolvedBase ? `${resolvedBase}${relativeUrl}` : relativeUrl;

      this.logger.log(`Saved file locally at ${fullPath} -> ${publicUrl}`);

      return {
        url: publicUrl,
        size: file.size,
        mimeType: file.mimetype,
      };
    } catch (err: any) {
      this.logger.error(`Error saving file locally: ${err.message}`);
      throw new BadRequestException(err.message || 'File upload failed');
    }
  }

  async uploadSandhaProof(
    file: FileUploadPayload,
    masjidId: string,
    userId: string,
  ): Promise<{ path: string; signedUrl: string; size: number; mimeType: string }> {
    const enrollment = await this.prisma.sandhaPlanMember.findFirst({
      where: { userId, plan: { masjidId, isActive: true } },
      select: { id: true },
    });
    if (!enrollment) {
      throw new ForbiddenException('Join an active Sandha plan before uploading a payment screenshot.');
    }
    if (!file?.buffer || !['image/jpeg', 'image/png', 'image/webp'].includes(file.mimetype)) {
      throw new BadRequestException('Upload a JPG, PNG, or WEBP payment screenshot.');
    }
    if (file.size > 8 * 1024 * 1024) {
      throw new BadRequestException('Payment screenshot must be 8 MB or smaller.');
    }
    const supabaseUrl = this.config.get<string>('SUPABASE_URL') || process.env.SUPABASE_URL;
    const supabaseKey = this.config.get<string>('SUPABASE_SECRET_KEY') || process.env.SUPABASE_SECRET_KEY;
    if (!supabaseUrl || !supabaseKey) {
      throw new BadRequestException('Private storage configuration is missing on the server.');
    }

    const extension = file.mimetype === 'image/png' ? 'png' : file.mimetype === 'image/webp' ? 'webp' : 'jpg';
    const path = `sandha-proofs/${masjidId}/${userId}/${uuidv4()}.${extension}`;
    const encodedPath = path.split('/').map(encodeURIComponent).join('/');
    const bucket = 'silah-private';
    const uploadResponse = await fetch(
      `${supabaseUrl}/storage/v1/object/${bucket}/${encodedPath}`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${supabaseKey}`,
          apikey: supabaseKey,
          'Content-Type': file.mimetype,
          'x-upsert': 'false',
        },
        body: file.buffer as any,
      },
    );
    if (!uploadResponse.ok) {
      const message = await uploadResponse.text();
      this.logger.error(`Private Sandha proof upload failed (${uploadResponse.status}).`);
      throw new BadRequestException(`Payment screenshot upload failed: ${message}`);
    }

    return {
      path,
      signedUrl: await this.createSandhaProofSignedUrl(path),
      size: file.size,
      mimeType: file.mimetype,
    };
  }

  async createSandhaProofSignedUrl(path: string): Promise<string> {
    if (!path.startsWith('sandha-proofs/')) {
      throw new BadRequestException('Invalid payment proof path.');
    }
    const supabaseUrl = this.config.get<string>('SUPABASE_URL') || process.env.SUPABASE_URL;
    const supabaseKey = this.config.get<string>('SUPABASE_SECRET_KEY') || process.env.SUPABASE_SECRET_KEY;
    if (!supabaseUrl || !supabaseKey) {
      throw new BadRequestException('Private storage configuration is missing on the server.');
    }
    const encodedPath = path.split('/').map(encodeURIComponent).join('/');
    const response = await fetch(
      `${supabaseUrl}/storage/v1/object/sign/silah-private/${encodedPath}`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${supabaseKey}`,
          apikey: supabaseKey,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ expiresIn: 3600 }),
      },
    );
    if (!response.ok) {
      const message = await response.text();
      this.logger.error(`Private Sandha proof signing failed (${response.status}).`);
      throw new BadRequestException('Payment proof is stored but could not be opened right now.');
    }
    const result = await response.json() as { signedURL?: string; signedUrl?: string };
    const signedPath = result.signedURL ?? result.signedUrl;
    if (!signedPath) throw new BadRequestException('Storage did not return a signed proof link.');
    return signedPath.startsWith('http') ? signedPath : `${supabaseUrl}/storage/v1${signedPath}`;
  }
}
