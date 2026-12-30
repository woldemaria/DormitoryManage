import { Catch, ExceptionFilter, HttpException, INestApplication } from '@nestjs/common';
import { Response } from 'express';

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  catch(exception: unknown, host: Parameters<ExceptionFilter['catch']>[1]): void {
    const ctx = host.switchToHttp();
    const res = ctx.getResponse<Response>();

    const isHttp = exception instanceof HttpException;
    const exceptionResponse = isHttp ? exception.getResponse() : undefined;
    const status = isHttp ? exception.getStatus() : 500;

    let message: unknown =
      exception instanceof Error ? exception.message : 'Internal server error';
    let error =
      status === 400
        ? 'Bad Request'
        : status === 401
          ? 'Unauthorized'
          : status === 403
            ? 'Forbidden'
            : status === 404
              ? 'Not Found'
              : status === 409
                ? 'Conflict'
                : status === 422
                  ? 'Unprocessable Entity'
                  : status >= 500
                    ? 'Internal Server Error'
                    : 'Error';

    if (exceptionResponse && typeof exceptionResponse === 'object') {
      const response = exceptionResponse as Record<string, unknown>;
      if ('message' in response) message = response['message'];
      if ('error' in response) error = String(response['error']);
    }

    if (status >= 500 && message === 'Internal server error') {
      message = exception instanceof Error ? exception.message : 'Internal server error';
    }

    res.status(status).json({
      statusCode: status,
      message,
      detail: message,
      error,
    });
  }
}

export function registerExceptionFilter(app: INestApplication): void {
  app.useGlobalFilters(new HttpExceptionFilter());
}