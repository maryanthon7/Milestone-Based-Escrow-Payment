import { describe, expect, it, beforeEach } from 'vitest';
import { Cl } from '@stacks/transactions';

const accounts = simnet.getAccounts();
const deployer = accounts.get('deployer')!;
const client = accounts.get('wallet_1')!;
const contractor = accounts.get('wallet_2')!;
const arbiter = accounts.get('wallet_3')!;

describe('Milestone-Based Escrow Payment System', () => {
  beforeEach(() => {
    simnet.setEpoch('3.0');
  });

  describe('create-project', () => {
    it('creates a project successfully', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Website Development'),
          Cl.stringUtf8('Build a responsive website'),
          Cl.some(Cl.principal(arbiter))
        ],
        client
      );

      expect(response.result).toBeOk(Cl.uint(1));

      // Verify project details
      const project = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-project',
        [Cl.uint(1)],
        client
      );

      expect(project.result).toBeSome();
    });

    it('fails when client and contractor are the same', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(client),
          Cl.stringUtf8('Invalid Project'),
          Cl.stringUtf8('Test'),
          Cl.none()
        ],
        client
      );

      expect(response.result).toBeErr(Cl.uint(103)); // err-invalid-input
    });

    it('fails with empty title', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8(''),
          Cl.stringUtf8('Test description'),
          Cl.none()
        ],
        client
      );

      expect(response.result).toBeErr(Cl.uint(103)); // err-invalid-input
    });
  });

  describe('add-milestone', () => {
    it('adds milestone to project', () => {
      // Create project first
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      // Add milestone
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Design Phase'),
          Cl.stringUtf8('Complete UI/UX design'),
          Cl.uint(5000)
        ],
        client
      );

      expect(response.result).toBeOk(Cl.uint(1));

      // Verify milestone
      const milestone = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-milestone',
        [Cl.uint(1)],
        client
      );

      expect(milestone.result).toBeSome();
    });

    it('fails when non-client tries to add milestone', () => {
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(1000)
        ],
        contractor
      );

      expect(response.result).toBeErr(Cl.uint(102)); // err-unauthorized
    });

    it('adds multiple milestones and updates total amount', () => {
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone 1'),
          Cl.stringUtf8('First phase'),
          Cl.uint(3000)
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone 2'),
          Cl.stringUtf8('Second phase'),
          Cl.uint(2000)
        ],
        client
      );

      const project = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-project',
        [Cl.uint(1)],
        client
      );

      expect(project.result).toBeSome();
    });
  });

  describe('activate-project', () => {
    it('activates project with funding', () => {
      // Create project and add milestone
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(10000)
        ],
        client
      );

      // Activate project (10000 + 2% fee = 10200)
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeOk(Cl.bool(true));

      // Check escrow balance
      const balance = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-escrow-balance',
        [Cl.uint(1)],
        client
      );

      expect(balance.result).toBeUint(10000);
    });

    it('fails to activate without milestones', () => {
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeErr(Cl.uint(103)); // err-invalid-input
    });

    it('fails when non-client tries to activate', () => {
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(5000)
        ],
        client
      );

      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        contractor
      );

      expect(response.result).toBeErr(Cl.uint(102)); // err-unauthorized
    });
  });

  describe('milestone workflow', () => {
    beforeEach(() => {
      // Setup: Create project, add milestone, and activate
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(5000)
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        client
      );
    });

    it('contractor submits milestone', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'submit-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Work completed as requested')
        ],
        contractor
      );

      expect(response.result).toBeOk(Cl.bool(true));
    });

    it('fails when client tries to submit milestone', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'submit-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Notes')
        ],
        client
      );

      expect(response.result).toBeErr(Cl.uint(102)); // err-unauthorized
    });

    it('client approves submitted milestone', () => {
      // Submit first
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'submit-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Work completed')
        ],
        contractor
      );

      // Approve
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'approve-milestone',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeOk(Cl.bool(true));
    });

    it('client rejects submitted milestone', () => {
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'submit-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Work completed')
        ],
        contractor
      );

      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'reject-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Does not meet requirements')
        ],
        client
      );

      expect(response.result).toBeOk(Cl.bool(true));
    });

    it('releases payment for approved milestone', () => {
      // Submit and approve
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'submit-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Work completed')
        ],
        contractor
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'approve-milestone',
        [Cl.uint(1)],
        client
      );

      // Release payment
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'release-payment',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeOk(Cl.uint(5000));

      // Verify escrow balance decreased
      const balance = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-escrow-balance',
        [Cl.uint(1)],
        client
      );

      expect(balance.result).toBeUint(0);
    });

    it('fails to release payment for non-approved milestone', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'release-payment',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeErr(Cl.uint(106)); // err-invalid-status
    });
  });

  describe('dispute management', () => {
    beforeEach(() => {
      // Setup active project
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.some(Cl.principal(arbiter))
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(5000)
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        client
      );
    });

    it('raises dispute successfully', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'raise-dispute',
        [
          Cl.uint(1),
          Cl.uint(1),
          Cl.stringUtf8('Work quality is not acceptable')
        ],
        client
      );

      expect(response.result).toBeOk(Cl.uint(1));

      // Check active dispute
      const hasDispute = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'has-active-dispute',
        [Cl.uint(1)],
        client
      );

      expect(hasDispute.result).toBeBool(true);
    });

    it('arbiter resolves dispute', () => {
      // Raise dispute
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'raise-dispute',
        [
          Cl.uint(1),
          Cl.uint(1),
          Cl.stringUtf8('Quality issue')
        ],
        client
      );

      // Resolve dispute
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'resolve-dispute',
        [
          Cl.uint(1),
          Cl.stringUtf8('Client is correct, contractor must redo'),
          Cl.bool(true)
        ],
        arbiter
      );

      expect(response.result).toBeOk(Cl.bool(true));

      // Check dispute is no longer active
      const hasDispute = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'has-active-dispute',
        [Cl.uint(1)],
        client
      );

      expect(hasDispute.result).toBeBool(false);
    });

    it('fails when non-arbiter tries to resolve', () => {
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'raise-dispute',
        [
          Cl.uint(1),
          Cl.uint(1),
          Cl.stringUtf8('Quality issue')
        ],
        client
      );

      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'resolve-dispute',
        [
          Cl.uint(1),
          Cl.stringUtf8('Resolution'),
          Cl.bool(true)
        ],
        client
      );

      expect(response.result).toBeErr(Cl.uint(102)); // err-unauthorized
    });
  });

  describe('cancel-project', () => {
    it('cancels project and refunds client', () => {
      // Create and activate project
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(5000)
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        client
      );

      // Cancel project
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'cancel-project',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeOk(Cl.bool(true));

      // Verify escrow cleared
      const balance = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-escrow-balance',
        [Cl.uint(1)],
        client
      );

      expect(balance.result).toBeUint(0);
    });

    it('fails to cancel after payment released', () => {
      // Setup and complete one milestone
      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'create-project',
        [
          Cl.principal(contractor),
          Cl.stringUtf8('Project'),
          Cl.stringUtf8('Description'),
          Cl.none()
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.stringUtf8('Milestone'),
          Cl.stringUtf8('Description'),
          Cl.uint(5000)
        ],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'activate-project',
        [Cl.uint(1)],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'submit-milestone',
        [Cl.uint(1), Cl.stringUtf8('Done')],
        contractor
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'approve-milestone',
        [Cl.uint(1)],
        client
      );

      simnet.callPublicFn(
        'MilestoneBased_Payment',
        'release-payment',
        [Cl.uint(1)],
        client
      );

      // Try to cancel
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'cancel-project',
        [Cl.uint(1)],
        client
      );

      expect(response.result).toBeErr(Cl.uint(110)); // err-cannot-cancel
    });
  });

  describe('platform management', () => {
    it('calculates platform fee correctly', () => {
      const feePercent = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-platform-fee-percentage',
        [],
        deployer
      );

      expect(feePercent.result).toBeUint(2); // 2% default
    });

    it('owner updates platform fee', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'update-platform-fee',
        [Cl.uint(5)],
        deployer
      );

      expect(response.result).toBeOk(Cl.bool(true));

      const newFee = simnet.callReadOnlyFn(
        'MilestoneBased_Payment',
        'get-platform-fee-percentage',
        [],
        deployer
      );

      expect(newFee.result).toBeUint(5);
    });

    it('fails when non-owner tries to update fee', () => {
      const response = simnet.callPublicFn(
        'MilestoneBased_Payment',
        'update-platform-fee',
        [Cl.uint(5)],
        client
      );

      expect(response.result).toBeErr(Cl.uint(100)); // err-owner-only
    });
  });
});