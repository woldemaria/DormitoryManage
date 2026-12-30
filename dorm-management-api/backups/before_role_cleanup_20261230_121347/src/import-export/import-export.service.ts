import { Injectable, BadRequestException } from '@nestjs/common';
import * as ExcelJS from 'exceljs';
import { parse } from 'csv-parse/sync';
import { stringify } from 'csv-stringify/sync';
import { runSql } from '../prisma/db-queries.js';

export type ImportResult = {
  totalRows: number;
  successCount: number;
  failedCount: number;
  batchId: string;
  status: 'COMPLETED' | 'FAILED' | 'PARTIAL';
  rows: Array<{
    rowNumber: number;
    isSuccess: boolean;
    errorMessage?: string;
    data?: unknown;
  }>;
};

export function buildCsvBuffer(
  headers: string[],
  rows: Array<Record<string, unknown>>,
): Buffer {
  const records = rows.map((row) =>
    Object.fromEntries(headers.map((h) => [h, row[h] ?? ''])),
  );
  return Buffer.from(stringify(records, { header: true, columns: headers }));
}

export function parseCsvFile(buffer: Buffer): Array<Record<string, unknown>> {
  const content = buffer.toString('utf-8');
  try {
    return parse(content, {
      columns: true,
      skip_empty_lines: true,
      trim: true,
    }) as Array<Record<string, unknown>>;
  } catch (e) {
    throw new BadRequestException('Invalid CSV file format');
  }
}

export async function parseXlsxFile(buffer: Buffer): Promise<Array<Record<string, unknown>>> {
  const workbook = new ExcelJS.Workbook();
  await workbook.xlsx.load(buffer as unknown as ArrayBuffer);
  const worksheet = workbook.worksheets[0];
  if (!worksheet) throw new BadRequestException('Empty workbook');

  const headers: string[] = [];
  const rows: Array<Record<string, unknown>> = [];
  let headerRowFound = false;

  worksheet.eachRow((row, _rowNumber) => {
    const values: unknown[] = [];
    row.eachCell((cell) => {
      values.push(cell.value);
    });

    if (!headerRowFound) {
      headers.push(...(values.filter((v) => v != null) as string[]));
      headerRowFound = true;
      return;
    }

    const obj: Record<string, unknown> = {};
    headers.forEach((h, i) => {
      obj[h] = values[i] ?? null;
    });
    rows.push(obj);
  });

  if (!headerRowFound) throw new BadRequestException('No header row found');
  return rows;
}

export async function buildXlsxBuffer(
  sheetName: string,
  headers: string[],
  rows: Array<Record<string, unknown>>,
): Promise<Buffer> {
  const workbook = new ExcelJS.Workbook();
  const worksheet = workbook.addWorksheet(sheetName);
  worksheet.columns = headers.map((h) => ({ header: h, key: h }));
  worksheet.addRows(rows.map((r) => Object.fromEntries(headers.map((h) => [h, r[h] ?? '']))));
  const buf = await workbook.xlsx.writeBuffer();
  return Buffer.from(buf as ArrayBuffer);
}

export async function validateUuid(
  value: unknown,
  field: string,
  rowNumber: number,
): Promise<string> {
  if (value == null || String(value).trim() === '') {
    throw new BadRequestException(`Row ${rowNumber}: ${field} is required`);
  }
  const id = String(value).trim();
  const uuidRegex = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;
  if (!uuidRegex.test(id)) {
    throw new BadRequestException(`Row ${rowNumber}: Invalid ${field} format`);
  }
  return id;
}

export async function requireExisting(
  id: string,
  table: string,
  field: string,
  rowNumber: number,
  extraWhere = '',
  extraParams: unknown[] = [],
): Promise<void> {
  const rows = await runSql(
    `SELECT id FROM ${table} WHERE id = $1 ${extraWhere}`,
    [id, ...extraParams],
  );
  if (!rows[0]) {
    throw new BadRequestException(
      `Row ${rowNumber}: ${field} '${id}' not found in ${table}`,
    );
  }
}

export async function requireUnique(
  table: string,
  column: string,
  value: unknown,
  rowNumber: number,
  field: string,
  extraWhere = '',
  extraParams: unknown[] = [],
): Promise<void> {
  const rows = await runSql(
    `SELECT id FROM ${table} WHERE ${column} = $1 ${extraWhere}`,
    [value, ...extraParams],
  );
  if (rows.length > 0) {
    throw new BadRequestException(
      `Row ${rowNumber}: Duplicate ${field} '${value}' already exists`,
    );
  }
}
