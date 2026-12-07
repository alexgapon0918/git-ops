# External Partner — S3 Bucket Access Guide

## Overview

- Read-only access to the `bulk-generation-goodloan` S3 bucket
- Access via the AWS Management Console (browser-based, no CLI/SDK needed)

## Prerequisites

- Credentials package from GoodLoan (provided separately via secure channel):
  - Console sign-in URL
  - Username
  - Temporary password
  - Direct bucket URL

## Step 1: First Login & Password Reset

1. Open the **console sign-in URL** provided in your credentials
2. Enter the username and temporary password
3. You will be prompted to create a new password
   - Minimum 14 characters
   - Must include: uppercase letter, lowercase letter, number, and special character
4. After setting your new password, you will remain signed in — proceed to Step 2

## Step 2: Access the S3 Bucket

1. Open the **direct bucket URL** provided in your credentials package
2. You should see the contents of the `bulk-generation-goodloan` bucket
3. Browse folders and files inside the bucket
4. Bookmark this URL for future use

**Notes:**

- You have **read-only** access — upload, delete, and modify operations are not permitted
- Your access is limited to this specific bucket only — other AWS services and the S3 bucket list page are not accessible
- Always use the direct bucket URL — do not navigate through the AWS Services menu

## Downloading Files

- **Single file:** Click the file name to open its detail page, then click **"Download"**
- **Multiple files:** Select the checkboxes next to files → click **"Download"**
- **Entire folder:** The AWS console does not support single-click folder download; select individual files within the folder instead

## Troubleshooting

| Issue | Solution |
|-------|----------|
| "Access Denied" when opening the bucket URL | Sign out and sign in again; your session may have expired |
| Blank page or error after signing in | Make sure you are using the direct bucket URL, not the S3 main page |
| Forgot password | Contact GoodLoan for a credential reset |
| "You are not authorized" on other AWS pages | Expected — your access is limited to this specific S3 bucket only |
| Console session expired | Sign in again; AWS console sessions expire after a period of inactivity |

## Security Reminders

- Do not share your credentials with anyone
- Do not create AWS access keys — programmatic access is not enabled for this account
- Report any suspicious activity to GoodLoan immediately
- Your access is reviewed periodically and may be revoked when no longer needed

## Support

For access issues or questions, contact: **[GoodLoan contact — to be filled in before sharing]**
