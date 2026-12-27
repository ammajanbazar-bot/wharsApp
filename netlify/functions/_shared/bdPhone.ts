export type BDOperator = 'Grameenphone' | 'Robi' | 'Airtel' | 'Banglalink' | 'Teletalk' | 'Unknown';

export interface NormalizedBDPhone {
  isValid: boolean;
  standardized: string | null;
  operator: BDOperator;
  reason?: string;
}

const OPERATOR_MAP: Record<string, BDOperator> = {
  '013': 'Grameenphone',
  '017': 'Grameenphone',
  '018': 'Robi',
  '016': 'Airtel',
  '014': 'Banglalink',
  '019': 'Banglalink',
  '015': 'Teletalk',
};

export function normalizeBDPhone(rawInput: string): NormalizedBDPhone {
  if (!rawInput) return { isValid: false, standardized: null, operator: 'Unknown', reason: 'Empty number' };

  const cleaned = rawInput.toString().replace(/[\s\-()]/g, '');
  const regex = /^(?:\+?88)?(01[3-9]\d{8})$/;
  const match = cleaned.match(regex);

  if (!match) {
    return {
      isValid: false,
      standardized: null,
      operator: 'Unknown',
      reason: 'Invalid Bangladesh mobile number format',
    };
  }

  const localNumber = match[1];
  const prefix = localNumber.substring(0, 3);
  const operator = OPERATOR_MAP[prefix] || 'Unknown';

  return {
    isValid: true,
    standardized: `+88${localNumber}`,
    operator,
  };
}
