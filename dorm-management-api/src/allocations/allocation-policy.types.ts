/**
 * Eligible student / bed data used by the deterministic allocation engine.
 * Everything here is loaded from the database — nothing is hardcoded policy.
 */
export type Gender = 'MALE' | 'FEMALE';

export interface AllocationPolicyRules {
  /** Only students with eligible_for_allocation = TRUE may be allocated. */
  requireEligibility: boolean;
  /** Enforce building/room gender restrictions. */
  enforceGenderRestrictions: boolean;
  /** Honour academic-year restrictions configured on buildings/rooms. */
  enforceAcademicYearRestrictions: boolean;
  /** Honour department restrictions configured on buildings/rooms. */
  enforceDepartmentRestrictions: boolean;
  /** Honour accessibility flags on beds/buildings for students with needs. */
  enforceAccessibility: boolean;
  /** Honour special accommodation requirements (strings must match). */
  enforceSpecialAccommodation: boolean;
  /** Honour room capacity across occupied + newly assigned beds. */
  enforceRoomCapacity: boolean;
  /** Never allocate into inactive buildings/rooms. */
  requireActiveAccommodation: boolean;
  /** Never touch occupied/reserved/maintenance beds. */
  availableBedsOnly: boolean;
  /** Weighted priority categories (highest first). */
  priorities: AllocationPriorityRule[];
  /** Tie-break ordering for candidate beds. */
  ordering: 'BUILDING_CODE_ASC' | 'PRIORITY_DESC';
  /** Whether to fill rooms to capacity before opening another room. */
  packRooms: boolean;
}

export interface AllocationPriorityRule {
  key: string;
  label: string;
  weight: number;
  enabled: boolean;
}

export interface StudentCandidate {
  id: string;
  studentId: string;
  fullName: string;
  gender: Gender;
  departmentId: string | null;
  departmentName: string | null;
  departmentCode: string | null;
  yearOfStudy: number;
  isEligible: boolean;
  eligibilityReason: string | null;
  accessibilityRequired: boolean;
  hasDisability: boolean;
  specialAccommodation: string | null;
  isReturningStudent: boolean;
  /** Active allocation (if any) across any academic year. */
  activeAllocationId: string | null;
  activeBedId: string | null;
  activeBuildingId: string | null;
  activeRoomId: string | null;
  preferences: {
    preferredBuildingId?: string | null;
    preferredRoomId?: string | null;
  };
}

export interface BedCandidate {
  id: string;
  bedNumber: string;
  status: string;
  isAccessible: boolean;
  roomId: string;
  roomNumber: string;
  roomType: string;
  capacity: number;
  roomIsActive: boolean;
  roomIsAccessible: boolean;
  roomGenderRestriction: string | null;
  roomMinYear: number | null;
  roomMaxYear: number | null;
  roomDepartmentRestriction: string[];
  roomSpecialNeeds: string | null;
  roomPriority: number;
  floorNumber: number;
  buildingId: string;
  buildingCode: string;
  buildingName: string;
  buildingGender: string | null;
  buildingIsActive: boolean;
  buildingIsAccessible: boolean;
  buildingMinYear: number | null;
  buildingMaxYear: number | null;
  buildingDepartmentRestriction: string[];
  buildingAcademicYearRestriction: string[];
  /** Occupied/reserved beds in this room (excluding tentatively assigned). */
  roomUsed: number;
}

export type AllocationDecision =
  | 'ALLOCATED'
  | 'NO_BED_AVAILABLE'
  | 'DUPLICATE_EXISTING'
  | 'INELIGIBLE'
  | 'FAILED';

export interface AllocationReason {
  code: string;
  message: string;
}

export interface AllocationPlanEntry {
  student: StudentCandidate;
  priorityScore: number;
  priorityBreakdown: Array<{
    key: string;
    label: string;
    weight: number;
    matched: boolean;
  }>;
  decision: AllocationDecision;
  building: BedCandidate['buildingCode'] | null;
  room: string | null;
  bed: string | null;
  buildingId: string | null;
  roomId: string | null;
  bedId: string | null;
  reason: AllocationReason;
  suitability: string[];
}

export const DEFAULT_ALLOCATION_POLICY: AllocationPolicyRules = {
  requireEligibility: true,
  enforceGenderRestrictions: true,
  enforceAcademicYearRestrictions: true,
  enforceDepartmentRestrictions: true,
  enforceAccessibility: true,
  enforceSpecialAccommodation: true,
  enforceRoomCapacity: true,
  requireActiveAccommodation: true,
  availableBedsOnly: true,
  priorities: [
    {
      key: 'ACCESSIBILITY',
      label: 'Accessibility requirement',
      weight: 100,
      enabled: true,
    },
    {
      key: 'SPECIAL_ACCOMMODATION',
      label: 'Special accommodation need',
      weight: 80,
      enabled: true,
    },
    {
      key: 'SENIORITY',
      label: 'Seniority / academic year',
      weight: 50,
      enabled: true,
    },
    {
      key: 'RETURNING_STUDENT',
      label: 'Returning student',
      weight: 30,
      enabled: true,
    },
    {
      key: 'DEPARTMENT',
      label: 'Department priority',
      weight: 20,
      enabled: true,
    },
    {
      key: 'OTHER',
      label: 'Other institution-defined priority',
      weight: 10,
      enabled: true,
    },
  ],
  ordering: 'BUILDING_CODE_ASC',
  packRooms: true,
};

export const POLICY_SETTING_KEY = 'allocation_policy';
